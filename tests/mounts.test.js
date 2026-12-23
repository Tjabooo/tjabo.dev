import test from "node:test";
import assert from "node:assert/strict";
import { isMounted, parseMounts } from "../lib/mounts.mjs";

test("mounts: read from the setting, junk ignored", () => {
	assert.deepEqual(parseMounts("tool=http://127.0.0.1:9000, nope, x=ftp://a"), [{ path: "/tool", target: "http://127.0.0.1:9000" }]);
	assert.deepEqual(parseMounts(""), []);
});

test("mounts: only the path itself and what is under it", () => {
	const m = parseMounts("tool=http://127.0.0.1:9000");
	assert.equal(isMounted("/tool", m), true);
	assert.equal(isMounted("/tool/data.json", m), true);
	assert.equal(isMounted("/tools", m), false);
	assert.equal(isMounted("/", m), false);
});
