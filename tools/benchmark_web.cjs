// Cold start on localhost. Run with playwright-core and Chrome installed:
// node tools/benchmark_web.cjs path/to/before web_build
// Each path must contain a release export processed by tools/split_pack.py.
const { chromium, devices } = require('playwright-core');
const fs = require('node:fs');
const http = require('node:http');
const path = require('node:path');

function serve(dir) {
	const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm' };
	return http.createServer((req, res) => {
		const file = req.url.split('?')[0].slice(1) || 'index.html';
		const full = path.join(dir, file);
		if (!/^[\w-][\w.-]*$/.test(file) || !fs.statSync(full, { throwIfNoEntry: false })?.isFile()) {
			res.writeHead(404).end();
			return;
		}
		res.writeHead(200, {
			'Content-Type': types[path.extname(file)] || 'application/octet-stream',
			'Content-Length': fs.statSync(full).size,
		});
		res.end(fs.readFileSync(full));
	});
}

// Observe the actual calls reaching WebGL, including the game's canvas overrides.
function monitor() {
	const gl = WebGL2RenderingContext.prototype;
	const stats = { linkMs: 0, genericPrograms: 0, genericDraws: 0, draws: 0 };
	const generic = new WeakSet();
	let current;
	for (const name of ['shaderSource', 'attachShader', 'useProgram', 'getProgramParameter',
		'drawArrays', 'drawElements', 'drawArraysInstanced', 'drawElementsInstanced', 'drawRangeElements']) {
		const original = gl[name];
		gl[name] = function (...args) {
			if (name === 'getProgramParameter') {
				const start = performance.now();
				const result = original.apply(this, args);
				stats.linkMs += performance.now() - start;
				return result;
			}
			if (name === 'shaderSource' && args[1].startsWith('#version 300 es\n#define DISABLE_LIGHT_AREA\n#define DISABLE_LIGHT_OMNI\n#define DISABLE_LIGHT_SPOT\n#define DISABLE_LIGHT_DIRECTIONAL\n#define DISABLE_REFLECTION_PROBE')) {
				generic.add(args[0]);
			}
			if (name === 'attachShader' && generic.has(args[1]) && !generic.has(args[0])) {
				generic.add(args[0]);
				stats.genericPrograms++;
			}
			if (name === 'useProgram') current = args[0];
			if (name.startsWith('draw')) {
				stats.draws++;
				if (generic.has(current)) stats.genericDraws++;
			}
			return original.apply(this, args);
		};
	}
	let stage;
	Object.defineProperty(window, 'bootStage', {
		configurable: true,
		get: () => stage,
		set: fn => { stage = n => {
			if (n === 5) stats.menuMs = Math.round(performance.now());
			return fn(n);
		}; },
	});
	const mark = performance.mark.bind(performance);
	performance.mark = (...args) => {
		const entry = mark(...args);
		if (args[0] === 'snow-world-ready') {
			console.log('BENCH ' + JSON.stringify({ ...stats,
				readyMs: Math.round(entry.startTime), linkMs: Math.round(stats.linkMs) }));
		}
		return entry;
	};
}

async function measure(url, mobile) {
	const browser = await chromium.launch({
		channel: 'chrome', args: ['--enable-gpu', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'],
	});
	let timeout;
	try {
		const page = await browser.newPage(mobile
			? { ...devices['Pixel 7'], deviceScaleFactor: 1, viewport: { width: 730, height: 360 } }
			: { viewport: { width: 800, height: 460 } });
		await page.addInitScript(monitor);
		const done = new Promise((resolve, reject) => {
			timeout = setTimeout(() => reject(new Error('World load timed out')), 380000);
			page.on('pageerror', reject);
			page.on('console', msg => {
				const text = msg.text();
				if (text.startsWith('BENCH ')) resolve(JSON.parse(text.slice(6)));
				if (msg.type() === 'error' && !text.includes('404')) reject(new Error(msg.location().url+' '+text.slice(0, 500)));
			});
		});
		const [stats] = await Promise.all([done, page.goto(url, { waitUntil: 'domcontentloaded', timeout: 380000 })]);
		if (!stats.menuMs || !stats.draws || stats.genericDraws) throw new Error(JSON.stringify(stats));
		return stats;
	} finally {
		clearTimeout(timeout);
		await browser.close();
	}
}

async function main() {
	const dirs = process.argv.slice(2);
	for (const dir of dirs.length ? dirs : ['web_build']) {
		const server = serve(dir);
		await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
		try {
			for (const profile of ['desktop', 'mobile']) {
				const result = await measure('http://127.0.0.1:' + server.address().port, profile === 'mobile');
				console.log(dir, profile, JSON.stringify(result));
			}
		} finally {
			server.close();
		}
	}
}
main().catch(error => { console.error(error); process.exitCode = 1; });
