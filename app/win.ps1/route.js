import { readFileSync } from "node:fs";
import path from "node:path";

export const dynamic = "force-dynamic";

// `irm https://tjabo.dev/win.ps1 | iex`: the EMBER for Windows setup/repair script (downloads/win.ps1).
// Served as text so Invoke-RestMethod hands iex a string, never cached so a fix is live right away.
export function GET() {
	const body = readFileSync(path.join(process.cwd(), "downloads", "win.ps1"), "utf8");
	return new Response(body, {
		headers: {
			"Content-Type": "text/plain; charset=utf-8",
			"Cache-Control": "no-store",
			"X-Robots-Tag": "noindex",
		},
	});
}
