#include "native_push.h"

#include <godot_cpp/core/class_db.hpp>

#include <TargetConditionals.h>

#if TARGET_OS_IOS
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <dlfcn.h>
#endif

using namespace godot;

NativePushIOS *NativePushIOS::singleton = nullptr;

#if TARGET_OS_IOS

// UserNotifications is loaded at run time (like PhotosUI in native_photos), so the app
// doesn't need to link it.
static UNUserNotificationCenter *center() {
	static bool loaded = false;
	if (!loaded) {
		loaded = true;
		dlopen("/System/Library/Frameworks/UserNotifications.framework/UserNotifications", RTLD_LAZY);
	}
	Class cls = NSClassFromString(@"UNUserNotificationCenter");
	return cls ? [cls currentNotificationCenter] : nil;
}

static String to_godot(NSString *s) {
	return String::utf8(s ? s.UTF8String : "");
}

// ---- The app delegate hands device tokens to whoever implements these two methods. Godot's
// delegate may already have them; we wrap them (keeping Godot's behaviour), or add them.

typedef void (*TokenIMP)(id, SEL, UIApplication *, NSData *);
typedef void (*FailIMP)(id, SEL, UIApplication *, NSError *);
static TokenIMP original_token = NULL;
static FailIMP original_fail = NULL;

static void yac_did_register(id self, SEL cmd, UIApplication *app, NSData *token) {
	if (original_token) {
		original_token(self, cmd, app, token);
	}
	const unsigned char *bytes = (const unsigned char *)token.bytes;
	NSMutableString *hex = [NSMutableString stringWithCapacity:token.length * 2];
	for (NSUInteger i = 0; i < token.length; i++) {
		[hex appendFormat:@"%02x", bytes[i]];
	}
	if (NativePushIOS::get_singleton()) {
		NativePushIOS::get_singleton()->deliver_token(to_godot(hex));
	}
}

static void yac_did_fail(id self, SEL cmd, UIApplication *app, NSError *error) {
	if (original_fail) {
		original_fail(self, cmd, app, error);
	}
	if (NativePushIOS::get_singleton()) {
		NativePushIOS::get_singleton()->report_token_failure(to_godot(error.localizedDescription));
	}
}

// Godot passes app-delegate events on to registered "services": the clean way in. Godot's
// class has been named differently across versions, so look for each.
@interface YACAppService : UIResponder <UIApplicationDelegate>
@end

@implementation YACAppService
- (void)application:(UIApplication *)app didRegisterForRemoteNotificationsWithDeviceToken:(NSData *)token {
	yac_did_register(nil, nil, app, token);
}
- (void)application:(UIApplication *)app didFailToRegisterForRemoteNotificationsWithError:(NSError *)error {
	yac_did_fail(nil, nil, app, error);
}
@end

static YACAppService *app_service = nil;

static bool add_godot_service() {
	SEL add = NSSelectorFromString(@"addService:");
	for (NSString *name in @[ @"GDTApplicationDelegate", @"GodotApplicationDelegate", @"GodotApplicalitionDelegate" ]) {
		Class cls = NSClassFromString(name);
		if (cls && [cls respondsToSelector:add]) {
			app_service = [YACAppService new];
			((void (*)(id, SEL, id))objc_msgSend)(cls, add, app_service);
			return true;
		}
	}
	return false;
}

static void hook_delegate() {
	static bool done = false;
	if (done) {
		return;
	}
	done = true;
	if (add_godot_service()) {
		return;
	}
	// Fallback: wrap the delegate's own methods (keeping what they did), or add them.
	id<UIApplicationDelegate> delegate = UIApplication.sharedApplication.delegate;
	if (delegate == nil) {
		return;
	}
	Class cls = [delegate class];
	SEL s1 = @selector(application:didRegisterForRemoteNotificationsWithDeviceToken:);
	Method m1 = class_getInstanceMethod(cls, s1);
	if (m1) {
		original_token = (TokenIMP)method_setImplementation(m1, (IMP)yac_did_register);
	} else {
		class_addMethod(cls, s1, (IMP)yac_did_register, "v@:@@");
	}
	SEL s2 = @selector(application:didFailToRegisterForRemoteNotificationsWithError:);
	Method m2 = class_getInstanceMethod(cls, s2);
	if (m2) {
		original_fail = (FailIMP)method_setImplementation(m2, (IMP)yac_did_fail);
	} else {
		class_addMethod(cls, s2, (IMP)yac_did_fail, "v@:@@");
	}
}

// ---- Notifications while the app is open, and taps on them.

@interface YACNotificationDelegate : NSObject <UNUserNotificationCenterDelegate>
@end

@implementation YACNotificationDelegate

// The app is open: the games already show whose turn it is, so just update the icon number.
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
	   willPresentNotification:(UNNotification *)notification
		 withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler {
	completionHandler(UNNotificationPresentationOptionBadge);
}

// A notification was tapped: remember which game it was for.
- (void)userNotificationCenter:(UNUserNotificationCenter *)center
	didReceiveNotificationResponse:(UNNotificationResponse *)response
			 withCompletionHandler:(void (^)(void))completionHandler {
	NSDictionary *info = response.notification.request.content.userInfo;
	Dictionary d;
	id game = info[@"game"];
	id game_id = info[@"game_id"];
	if ([game isKindOfClass:[NSString class]]) {
		d["game"] = to_godot(game);
	}
	if ([game_id isKindOfClass:[NSString class]]) {
		d["game_id"] = to_godot(game_id);
	}
	if (NativePushIOS::get_singleton()) {
		NativePushIOS::get_singleton()->report_opened(d);
	}
	completionHandler();
}

@end

static YACNotificationDelegate *notification_delegate = nil;

static NSString *status_name(UNAuthorizationStatus s) {
	switch (s) {
		case UNAuthorizationStatusNotDetermined:
			return @"not_determined";
		case UNAuthorizationStatusDenied:
			return @"denied";
		default:
			return @"authorized"; // authorized, provisional, ephemeral
	}
}

static void register_now() {
	dispatch_async(dispatch_get_main_queue(), ^{
		hook_delegate();
		[UIApplication.sharedApplication registerForRemoteNotifications];
	});
}

#endif // TARGET_OS_IOS

void NativePushIOS::_bind_methods() {
	ClassDB::bind_method(D_METHOD("is_available"), &NativePushIOS::is_available);
	ClassDB::bind_method(D_METHOD("check_status"), &NativePushIOS::check_status);
	ClassDB::bind_method(D_METHOD("request_permission"), &NativePushIOS::request_permission);
	ClassDB::bind_method(D_METHOD("register_if_allowed"), &NativePushIOS::register_if_allowed);
	ClassDB::bind_method(D_METHOD("set_badge", "count"), &NativePushIOS::set_badge);
	ClassDB::bind_method(D_METHOD("take_opened"), &NativePushIOS::take_opened);
	ADD_SIGNAL(MethodInfo("status", PropertyInfo(Variant::STRING, "status")));
	ADD_SIGNAL(MethodInfo("permission_result", PropertyInfo(Variant::BOOL, "granted")));
	ADD_SIGNAL(MethodInfo("token_ready", PropertyInfo(Variant::STRING, "token")));
	ADD_SIGNAL(MethodInfo("token_failed", PropertyInfo(Variant::STRING, "reason")));
	ADD_SIGNAL(MethodInfo("opened", PropertyInfo(Variant::DICTIONARY, "info")));
}

NativePushIOS *NativePushIOS::get_singleton() {
	return singleton;
}

NativePushIOS::NativePushIOS() {
	singleton = this;
#if TARGET_OS_IOS
	// Set early so a notification that launched the app still reaches us.
	notification_delegate = [YACNotificationDelegate new];
	center().delegate = notification_delegate;
#endif
}

NativePushIOS::~NativePushIOS() {
	if (singleton == this) {
		singleton = nullptr;
	}
}

bool NativePushIOS::is_available() const {
#if TARGET_OS_IOS
	return true;
#else
	return false;
#endif
}

void NativePushIOS::check_status() {
#if TARGET_OS_IOS
	[center() getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
		if (NativePushIOS::get_singleton()) {
			NativePushIOS::get_singleton()->report_status(to_godot(status_name(settings.authorizationStatus)));
		}
	}];
#else
	report_status("unavailable");
#endif
}

void NativePushIOS::request_permission() {
#if TARGET_OS_IOS
	UNAuthorizationOptions opts = UNAuthorizationOptionAlert | UNAuthorizationOptionBadge | UNAuthorizationOptionSound;
	[center() requestAuthorizationWithOptions:opts
																	   completionHandler:^(BOOL granted, NSError *error) {
		if (NativePushIOS::get_singleton()) {
			NativePushIOS::get_singleton()->report_permission(granted);
		}
		if (granted) {
			register_now();
		}
	}];
#else
	report_permission(false);
#endif
}

void NativePushIOS::register_if_allowed() {
#if TARGET_OS_IOS
	[center() getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
		UNAuthorizationStatus s = settings.authorizationStatus;
		if (NativePushIOS::get_singleton()) {
			NativePushIOS::get_singleton()->report_status(to_godot(status_name(s)));
		}
		if (s != UNAuthorizationStatusNotDetermined && s != UNAuthorizationStatusDenied) {
			register_now();
		}
	}];
#endif
}

void NativePushIOS::set_badge(int p_count) {
#if TARGET_OS_IOS
	NSInteger n = MAX(0, p_count);
	dispatch_async(dispatch_get_main_queue(), ^{
		if (@available(iOS 16.0, *)) {
			[center() setBadgeCount:n withCompletionHandler:nil];
		} else {
			UIApplication.sharedApplication.applicationIconBadgeNumber = n;
		}
	});
#endif
}

Dictionary NativePushIOS::take_opened() {
	Dictionary d = opened;
	opened = Dictionary();
	return d;
}

void NativePushIOS::report_status(const String &p_status) {
	call_deferred("emit_signal", "status", p_status);
}

void NativePushIOS::report_permission(bool p_granted) {
	call_deferred("emit_signal", "permission_result", p_granted);
}

void NativePushIOS::deliver_token(const String &p_hex) {
	call_deferred("emit_signal", "token_ready", p_hex);
}

void NativePushIOS::report_token_failure(const String &p_reason) {
	call_deferred("emit_signal", "token_failed", p_reason);
}

void NativePushIOS::report_opened(const Dictionary &p_info) {
	opened = p_info;
	call_deferred("emit_signal", "opened", p_info);
}
