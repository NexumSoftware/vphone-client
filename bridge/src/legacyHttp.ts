import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { sendVPhoneCommand } from "./vphoneSocket.js";
import { socketPathFor, type BridgeConfig } from "./config.js";

const COMMANDS = new Set(["tap", "swipe", "key", "type", "typeText", "touch", "multiTouch"]);
const MAX_BODY = 64 * 1024;

const MAX_CAMERA_FRAME = 512 * 1024;
const cameraFrames = new Map<string, { jpeg: Buffer; receivedAt: number; sequence: number }>();
const cameraSequence = new Map<string, number>();

function cameraName(value: string | null): "front" | "back" | null {
  return value === "front" || value === "back" ? value : null;
}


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

      if (req.method === "POST" && url.pathname === "/legacy/camera/frame") {
        const camera = cameraName(url.searchParams.get("camera"));
        if (!camera) {
          reply(res, 400, JSON.stringify({ ok: false, error: "camera must be front or back" }));
          return;
        }
        const chunks: Buffer[] = [];
        let size = 0;
        for await (const chunk of req) {
          const part = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
          size += part.length;
          if (size > MAX_CAMERA_FRAME) {
            reply(res, 413, JSON.stringify({ ok: false, error: "camera frame too large" }));
            return;
          }
          chunks.push(part);
        }
        const jpeg = Buffer.concat(chunks);
        if (jpeg.length < 4 || jpeg[0] !== 0xff || jpeg[1] !== 0xd8 ||
            jpeg[jpeg.length - 2] !== 0xff || jpeg[jpeg.length - 1] !== 0xd9) {
          reply(res, 415, JSON.stringify({ ok: false, error: "expected a JPEG frame" }));
          return;
        }
        const sequence = (cameraSequence.get(camera) ?? 0) + 1;
        cameraSequence.set(camera, sequence);
        cameraFrames.set(camera, { jpeg, receivedAt: Date.now(), sequence });
        reply(res, 202, JSON.stringify({ ok: true, camera, sequence, bytes: jpeg.length }));
        return;
      }
      if (req.method === "GET" && url.pathname === "/legacy/camera/latest") {
        const camera = cameraName(url.searchParams.get("camera"));
        if (!camera) {
          reply(res, 400, JSON.stringify({ ok: false, error: "camera must be front or back" }));
          return;
        }
        const frame = cameraFrames.get(camera);
        if (!frame) {
          reply(res, 404, JSON.stringify({ ok: false, error: "no camera frame received" }));
          return;
        }
        res.writeHead(200, {
          "content-type": "image/jpeg",
          "cache-control": "no-store",
          "content-length": frame.jpeg.length,
          "x-camera": camera,
          "x-sequence": String(frame.sequence),
          "x-received-at": String(frame.receivedAt),
        });
        res.end(frame.jpeg);
        return;
      }
      if (req.method === "GET" && url.pathname === "/legacy/camera/status") {
        const status = Object.fromEntries(["front", "back"].map((camera) => {
          const frame = cameraFrames.get(camera);
          return [camera, frame ? { sequence: frame.sequence, receivedAt: frame.receivedAt, ageMs: Date.now() - frame.receivedAt, bytes: frame.jpeg.length } : null];
        }));
        reply(res, 200, JSON.stringify({ ok: true, cameras: status, ingest: "LAN JPEG; awaiting host producer" }));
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
