import { serve } from "@hono/node-server";
import { networkInterfaces } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { createApp } from "./app.js";
import { openDatabase } from "./db/database.js";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

const port = Number(process.env.PORT ?? "8787");
const host = process.env.HOST ?? "0.0.0.0";
const dbPath =
  process.env.VLOAD_DB_PATH ??
  path.resolve(__dirname, "../data/vload.sqlite");

const db = openDatabase(dbPath);
const app = createApp(db);

serve({ fetch: app.fetch, port, hostname: host }, (info) => {
  console.log(
    `VLoad server listening on http://${host}:${info.port} (db: ${dbPath})`
  );
  for (const addresses of Object.values(networkInterfaces())) {
    for (const address of addresses ?? []) {
      if (address.family === "IPv4" && !address.internal) {
        console.log(`LAN: http://${address.address}:${info.port}`);
      }
    }
  }
});
