import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { sendVPhoneCommand } from "./vphoneSocket.js";
import { socketPathFor, type BridgeConfig } from "./config.js";

const COMMANDS = new Set(["tap", "swipe", "key", "type", "typeText", "touch", "multiTouch"]);
const MAX_BODY = 64 * 1024;

function reply(res: ServerResponse, status: number, body: string, type = "application/json") {
  res.writeHead(status, { "content-type": type, "cache-control": "no-store", "content-length": Buffer.byteLength(body) });
  res.end(body);
}

function readJson(req: IncomingMessage): Promise<Record<string, unknown>> {
  return new Promise((resolve, reject) => {
    let body = "";
    req.setEncoding("utf8");
    req.on("data", (chunk: string) => {
      body += chunk;
      if (Buffer.byteLength(body) > MAX_BODY) {
        reject(new Error("request too large"));
        req.destroy();
      }
    });
    req.on("end", () => {
      try {
        const value = JSON.parse(body);
        if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("JSON object required");
        resolve(value as Record<string, unknown>);
      } catch (error) { reject(error); }
    });
    req.on("error", reject);
  });
}

/**
 * Small HTTP/JSON + JPEG compatibility API for legacy iOS clients.
 * It intentionally lives beside (not in place of) the modern WebSocket API.
 */
export function startLegacyHttp(config: BridgeConfig): void {
  const server = createServer(async (req, res) => {
    if (req.headers["x-vphone-token"] !== config.token) {
      reply(res, 401, JSON.stringify({ ok: false, error: "unauthorized" }));
      return;
    }
    const url = new URL(req.url ?? "/", "http://127.0.0.1");
    const vmName = url.searchParams.get("vm") || config.vmName;
    try {
      if (req.method === "GET" && url.pathname === "/legacy/health") {
        reply(res, 200, JSON.stringify({ ok: true, vm: vmName, api: 1 }));
        return;
      }
      if (req.method === "GET" && url.pathname === "/legacy/snapshot") {
        const result = await sendVPhoneCommand(socketPathFor(config, vmName), {
          t: "screenshot", scale: 1, quality: 0.65,
        });
        if (typeof result.image !== "string") {
          reply(res, 502, JSON.stringify({ ok: false, error: "host returned no screenshot" }));
          return;
        }
        const jpeg = Buffer.from(result.image, "base64");
        res.writeHead(200, {
          "content-type": "image/jpeg",
          "cache-control": "no-store",
          "content-length": jpeg.length,
          "x-screen-width": String(result.screenWidth ?? ""),
          "x-screen-height": String(result.screenHeight ?? ""),
        });
        res.end(jpeg);
        return;
      }
      if (req.method === "POST" && url.pathname === "/legacy/command") {
        const command = await readJson(req);
        const type = command.t;
        if (typeof type !== "string" || !COMMANDS.has(type)) {
          reply(res, 400, JSON.stringify({ ok: false, error: "unsupported command" }));
          return;
        }
        const result = await sendVPhoneCommand(socketPathFor(config, vmName), command);
        const { image: _image, ...safeResult } = result;
        reply(res, 200, JSON.stringify(safeResult));
        return;
      }
      reply(res, 404, JSON.stringify({ ok: false, error: "not found" }));
    } catch (error) {
      reply(res, 502, JSON.stringify({ ok: false, error: String((error as Error).message ?? error) }));
    }
  });
  const port = config.legacyHttpPort ?? 8788;
  server.listen(port, "0.0.0.0", () => {
    console.log(`[legacy] HTTP compatibility API listening on http://0.0.0.0:${port}`);
  });
}
