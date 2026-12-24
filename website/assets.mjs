import { mkdir, copyFile } from "node:fs/promises";
import sharp from "sharp";

await mkdir("public/media", { recursive: true });
for (const view of ["home", "search"]) {
  await sharp("../docs/images/vyt-" + view + ".png")
    .webp({ quality: 92 })
    .toFile("public/media/" + view + ".webp");
}
await sharp("../Resources/AppIcon.png")
  .resize(192)
  .png()
  .toFile("public/media/icon.png");
await copyFile("../docs/images/vyt-social.jpg", "public/media/social.jpg");
