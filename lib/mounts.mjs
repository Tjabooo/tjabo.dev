// Other local apps served under a path of this site: MOUNTS="path=http://127.0.0.1:1234,other=http://…".
// next.config.mjs forwards the requests, proxy.js keeps the language rewrite away from them.
export function parseMounts(value = process.env.MOUNTS) {
	return String(value || "")
		.split(",")
		.map((entry) => entry.trim().match(/^([a-z0-9-]+)=(https?:\/\/[^\s/]+)\/?$/i))
		.filter(Boolean)
		.map(([, path, target]) => ({ path: `/${path}`, target }));
}

export const isMounted = (pathname, mounts = parseMounts()) =>
	mounts.some(({ path }) => pathname === path || pathname.startsWith(`${path}/`));
