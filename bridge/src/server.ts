import { WebSocketServer } from "ws";
import { loadConfig, socketPathFor } from "./config.js";
import { listVMs, vmInfo } from "./vphoneCli.js";
import { sendVPhoneCommand } from "./vphoneSocket.js";
import { startVideoStream } from "./videoStream.js";
import { UdpVideoServer } from "./udpVideo.js";
import { startLegacyHttp } from "./legacyHttp.js";
const config=loadConfig();
startLegacyHttp(config);
const RAW_SOCKET_COMMANDS=new Set(["screenshot","tap","swipe","key","type","typeText","requestKeyFrame","setBitrate","touch","multiTouch"]);
const wss=new WebSocketServer({port:config.port,perMessageDeflate:false});
const udpServer=new UdpVideoServer(config.port+1); udpServer.start();
console.log(`[bridge] listening on ws://0.0.0.0:${config.port}`);
console.log(`[bridge] udp video on ${config.port+1}`);
console.log(`[bridge] default VM: ${config.vmName}`);
console.log(`[bridge] token: ${config.token}`);
wss.on("connection",(ws,req)=>{
 const url=new URL(req.url??"/","http://localhost");
 const token=url.searchParams.get("token")??req.headers["x-vphone-token"];
 if(token!==config.token){ws.close(4001,"unauthorized");return;}
 req.socket.setNoDelay(true); console.log(`[bridge] client connected from ${req.socket.remoteAddress}`);
 let videoSocket:import("node:net").Socket|undefined; let udpSessionId:string|undefined; let lastInputAt=0;
 ws.on("message",async(raw)=>{
  let msg:Record<string,unknown>; try{msg=JSON.parse(raw.toString());}catch{ws.send(JSON.stringify({ok:false,error:"invalid JSON"}));return;}
  const type=msg.t as string|undefined; const vmName=(msg.vm as string|undefined)??config.vmName;
  if(config.logInput&&(type==="touch"||type==="multiTouch")){const now=Date.now();const delta=lastInputAt?now-lastInputAt:0;lastInputAt=now;const phase=(msg.phase as string)??((msg.touches as Array<{phase?:string}>|undefined)?.[0]?.phase??"?");console.log(`[input] ${type}/${phase} +${String(delta).padStart(4)}ms`);}
  try{
   if(type==="list_vms"){ws.send(JSON.stringify({ok:true,t:"list_vms",vms:await listVMs(config.vphoneCliBin)}));return;}
   if(type==="ping"){ws.send(JSON.stringify({ok:true,t:"pong",ts:msg.ts}));return;}
   if(type==="videoStream"){videoSocket?.destroy();const sid=typeof msg.udpSession==="string"?msg.udpSession:undefined;videoSocket=startVideoStream(ws,socketPathFor(config,vmName),msg,vmName,sid?{server:udpServer,sessionId:sid}:undefined);if(sid)udpSessionId=sid;return;}
   if(type==="vm_info"){ws.send(JSON.stringify({ok:true,t:"vm_info",info:await vmInfo(config.vphoneCliBin,vmName)}));return;}
   if(type&&RAW_SOCKET_COMMANDS.has(type)){const response=await sendVPhoneCommand(socketPathFor(config,vmName),msg);const {image,...status}=response as {image?:string;[k:string]:unknown};ws.send(JSON.stringify({...status,t:type,hasImage:Boolean(image)}));if(image)ws.send(Buffer.from(image,"base64"),{binary:true});return;}
   ws.send(JSON.stringify({ok:false,error:`unknown command: ${type}`}));
  }catch(err){ws.send(JSON.stringify({ok:false,t:type,error:String((err as Error).message??err)}));}
 });
 ws.on("close",()=>{videoSocket?.destroy();if(udpSessionId)udpServer.forget(udpSessionId);console.log("[bridge] client disconnected");});
});
