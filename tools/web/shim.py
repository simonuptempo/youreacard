
s=open('index.html').read()
shim="""		<script>
// Cloudflare Pages serves files up to 25 MB, so the engine (index.wasm) and game data (index.pck)
// ship gzipped; this unpacks them in the browser as Godot asks for them.
(function () {
	const realFetch = window.fetch.bind(window);
	window.fetch = function (input, init) {
		const url = typeof input === 'string' ? input : input.url;
		const m = /(^|\/)index\.(wasm|pck)(\?.*)?$/.exec(url);
		if (!m) return realFetch(input, init);
		return realFetch(url.replace(/index\.(wasm|pck)/, 'index.$1.gz'), init).then(function (r) {
			if (!r.ok) return r;
			const body = r.body.pipeThrough(new DecompressionStream('gzip'));
			return new Response(body, { status: 200, headers: { 'Content-Type': m[2] === 'wasm' ? 'application/wasm' : 'application/octet-stream' } });
		});
	};
})();
		</script>
"""
assert '<script src="index.js"></script>' in s
s=s.replace('		<script src="index.js"></script>', shim+'		<script src="index.js"></script>',1)
open('index.html','w').write(s)
