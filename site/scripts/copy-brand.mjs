// Copies the logo and favicons from the app's Resources/brand/ into public/, so the site
// and the app share one set of files. Runs before dev, build and generate:og.
import { copyFile, mkdir } from "node:fs/promises";
import path from "node:path";

const root = process.cwd();
const brand = path.join(root, "..", "Resources", "brand");
const files = ["favicon.ico", "favicon.svg", "logo-512.png", "logo-1024.png"];

await mkdir(path.join(root, "public"), { recursive: true });
for (const file of files) {
  await copyFile(path.join(brand, file), path.join(root, "public", file));
}
