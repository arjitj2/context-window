// The version and minimum macOS shown on the site, read from the app's Info.plist when the site builds.
// scripts/release.sh sets the version there, so the site follows each release without being edited.
import { readFileSync } from "node:fs";
import path from "node:path";

const plist = readFileSync(path.join(process.cwd(), "..", "Resources", "Info.plist"), "utf8");

function value(key: string): string {
  const match = plist.match(new RegExp(`<key>${key}</key>\\s*<string>([^<]+)</string>`));
  if (!match) throw new Error(`Resources/Info.plist has no ${key}`);
  return match[1];
}

export const version = value("CFBundleShortVersionString");
/** "14.0" reads as "macOS 14". */
export const minimumMacOS = value("LSMinimumSystemVersion").replace(/\.0$/, "");
export const releaseNote = `Version ${version} · macOS ${minimumMacOS} or later`;
