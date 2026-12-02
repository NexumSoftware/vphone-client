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
    const url = new URL(req.url ?? "/", "http://127.0.0.1");
    if (req.method === "GET" && (url.pathname === "/" || url.pathname === "/app")) {
      reply(res, 200, "<!doctype html><html><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no\"><meta name=\"apple-mobile-web-app-capable\" content=\"yes\"><meta name=\"apple-mobile-web-app-status-bar-style\" content=\"black-translucent\"><title>vPhone</title><style>\nhtml,body{margin:0;width:100%;height:100%;overflow:hidden;background:#000;color:#fff;font-family:-apple-system,Helvetica,Arial;-webkit-user-select:none;user-select:none}#screen{position:absolute;inset:0;width:100%;height:100%;object-fit:contain;background:#000;touch-action:none}#status{position:absolute;left:12px;bottom:10px;font-size:11px;color:#aaa;text-shadow:0 1px 3px #000;pointer-events:none}#toggle{position:absolute;right:8px;top:8px;width:30px;height:30px;border:0;border-radius:18px;background:rgba(255,255,255,.08);color:rgba(255,255,255,.3);font-size:17px}#panel{display:none;position:absolute;right:8px;top:44px;padding:8px;background:rgba(20,20,20,.94);border:1px solid #444;border-radius:10px;z-index:5}button{font-size:14px;padding:9px 12px;margin:3px;border:1px solid #555;border-radius:8px;background:#292929;color:white}#connect{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;background:#080808;z-index:10}#card{width:82%;max-width:340px}input{box-sizing:border-box;width:100%;padding:13px;margin:7px 0;background:#1b1b1b;border:1px solid #555;border-radius:8px;color:white;font-size:16px}#go{width:100%;background:#1769aa;border:0}</style></head><body>\n<img id=\"screen\"><div id=\"status\">vPhone · disconnected</div><button id=\"toggle\">···</button><div id=\"panel\"><button data-key=\"home\">Home</button><button data-key=\"power\">Power</button><button data-key=\"voldown\">Vol −</button><button data-key=\"volup\">Vol +</button><button id=\"reconnect\">Reconnect</button><button id=\"hide\">Hide</button></div>\n<div id=\"connect\"><div id=\"card\"><div style=\"font-size:25px;margin-bottom:8px\">vPhone</div><div style=\"color:#aaa;font-size:13px;margin-bottom:12px\">Connect to your Mac on the same Wi-Fi network.</div><input id=\"token\" type=\"password\" placeholder=\"Bridge access token\" autocapitalize=\"off\" autocorrect=\"off\"><button id=\"go\">Connect</button><div id=\"error\" style=\"color:#f88;font-size:12px;margin-top:10px\"></div></div></div>\n<script>(function(){var token=\"\",img=document.getElementById(\"screen\"),status=document.getElementById(\"status\"),panel=document.getElementById(\"panel\"),active={},nextId=1,queue=Promise.resolve(),timer=null;\nfunction api(path,method,data){return new Promise(function(resolve,reject){var x=new XMLHttpRequest();x.open(method,\"/legacy/\"+path,true);x.setRequestHeader(\"X-VPhone-Token\",token);if(data){x.setRequestHeader(\"Content-Type\",\"application/json\");x.send(JSON.stringify(data));}else x.send();x.onload=function(){if(x.status>=200&&x.status<300)resolve(x.responseText);else reject(new Error(\"HTTP \"+x.status));};x.onerror=function(){reject(new Error(\"Network error\"));};});}\nfunction command(obj){queue=queue.then(function(){return api(\"command\",\"POST\",obj);}).catch(function(){status.textContent=\"Reconnecting…\";});}\nfunction refresh(){if(!token)return;var next=new Image();next.onload=function(){img.src=next.src;status.textContent=\"Connected · local Wi-Fi\";document.getElementById(\"connect\").style.display=\"none\";};next.onerror=function(){status.textContent=\"Waiting for vPhone…\";};next.src=\"/legacy/snapshot?token=\"+encodeURIComponent(token)+\"&t=\"+Date.now();}\nfunction connect(){token=document.getElementById(\"token\").value.trim();if(!token)return;api(\"health\",\"GET\").then(function(){try{localStorage.setItem(\"vphone-token\",token);}catch(e){}document.getElementById(\"connect\").style.display=\"none\";refresh();if(timer)clearInterval(timer);timer=setInterval(refresh,500);}).catch(function(){document.getElementById(\"error\").textContent=\"Could not connect. Check token and make sure the Mac bridge is running.\";});}\ndocument.getElementById(\"go\").onclick=connect;document.getElementById(\"token\").addEventListener(\"keydown\",function(e){if(e.key===\"Enter\")connect();});\ndocument.getElementById(\"toggle\").onclick=function(){panel.style.display=panel.style.display===\"block\"?\"none\":\"block\";};document.getElementById(\"hide\").onclick=function(){panel.style.display=\"none\";};document.getElementById(\"reconnect\").onclick=refresh;\npanel.addEventListener(\"click\",function(e){var k=e.target.getAttribute(\"data-key\");if(k)command({t:\"key\",name:k,screen:false});});\nfunction sendTouches(list,phase){var out=[];for(var i=0;i<list.length;i++){var t=list[i],id=t.identifier;if(active[id]===undefined)active[id]=nextId++;out.push({id:active[id],phase:phase,x:t.clientX,y:t.clientY});if(phase===\"up\")delete active[id];}var r=img.getBoundingClientRect(),w=img.clientWidth||1,h=img.clientHeight||1;for(var j=0;j<out.length;j++){out[j].x=Math.max(0,Math.min(640,(out[j].x-r.left)/w*640));out[j].y=Math.max(0,Math.min(960,(out[j].y-r.top)/h*960));}if(out.length)command({t:\"multiTouch\",touches:out,screen:false});}\nimg.addEventListener(\"touchstart\",function(e){e.preventDefault();sendTouches(e.changedTouches,\"down\");},false);img.addEventListener(\"touchmove\",function(e){e.preventDefault();sendTouches(e.changedTouches,\"move\");},false);img.addEventListener(\"touchend\",function(e){e.preventDefault();sendTouches(e.changedTouches,\"up\");},false);img.addEventListener(\"touchcancel\",function(e){e.preventDefault();sendTouches(e.changedTouches,\"up\");},false);\nvar saved=null;try{saved=localStorage.getItem(\"vphone-token\");}catch(e){}if(saved){document.getElementById(\"token\").value=saved;connect();}window.addEventListener(\"orientationchange\",function(){setTimeout(refresh,250);});})();</script></body></html>", "text/html; charset=utf-8");
      return;
    }
    const suppliedToken = req.headers["x-vphone-token"] ?? url.searchParams.get("token");
    if (suppliedToken !== config.token) {
      reply(res, 401, JSON.stringify({ ok: false, error: "unauthorized" }));
      return;
    }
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
