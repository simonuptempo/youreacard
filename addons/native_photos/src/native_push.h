#pragma once
// Notifications for iOS (You're a Card): asks permission, hands the game this phone's device
// token, sets the number on the app icon, and reports which game a tapped notification was for.
// On other platforms every call reports that it isn't available.

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>

namespace godot {

class NativePushIOS : public Object {
	GDCLASS(NativePushIOS, Object);

	static NativePushIOS *singleton;
	Dictionary opened;      // the last tapped notification's extra data, until taken

protected:
	static void _bind_methods();

public:
	static NativePushIOS *get_singleton();

	NativePushIOS();
	~NativePushIOS();

	bool is_available() const;          // true on iOS
	void check_status();                // emits status("not_determined" | "denied" | "authorized")
	void request_permission();          // the system prompt (once); emits permission_result, then token_ready
	void register_if_allowed();         // no prompt: refreshes the token when already allowed
	void set_badge(int p_count);        // the number on the app icon (0 clears it)
	Dictionary take_opened();           // {game, game_id} of a tapped notification, once

	// Called by the native side; signals go out on Godot's main loop.
	void report_status(const String &p_status);
	void report_permission(bool p_granted);
	void deliver_token(const String &p_hex);
	void report_token_failure(const String &p_reason);
	void report_opened(const Dictionary &p_info);
};

} // namespace godot
