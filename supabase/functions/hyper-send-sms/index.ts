// Staged, inactive Supabase Send SMS Hook. No credentials in this file.
import { Webhook } from "https://esm.sh/standardwebhooks@1.0.0";

const reply = (status, message) => new Response(
  JSON.stringify(status === 200 ? {} : {error:{http_code:status,message}}),
  {status,headers:{"Content-Type":"application/json","Cache-Control":"no-store"}}
);
function normalizePhone(value){
  const s=String(value??"").replace(/[\s()-]/g,"");
  const p=s.startsWith("00")?"+"+s.slice(2):s.startsWith("0")?"+2"+s:s.startsWith("+")?s:"+"+s;
  return /^\+201[0125][0-9]{8}$/.test(p)?p:null;
}
function providerConfig(){
  // Explicit activation required; never infer production from existing credentials.
  if(Deno.env.get("HYPER_SMS_LIVE")!=="true"||Deno.env.get("HYPER_SMS_PROVIDER")!=="smsmisr")return null;
  if(Deno.env.get("SMSMISR_ENVIRONMENT")!=="1")return null;
  const username=Deno.env.get("SMSMISR_USERNAME"),password=Deno.env.get("SMSMISR_PASSWORD"),sender=Deno.env.get("SMSMISR_SENDER_TOKEN"),template=Deno.env.get("SMSMISR_TEMPLATE_TOKEN");
  // Confirm OTP-specific success code against account API documentation first.
  const successCode=Deno.env.get("SMSMISR_OTP_SUCCESS_CODE");
  return username&&password&&sender&&template&&successCode==="4901"?{username,password,sender,template,successCode}:null;
}
async function authorize(eventId,phone){
  const url=Deno.env.get("SUPABASE_URL"),key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if(!url||!key)throw Error("Server configuration missing");
  const r=await fetch(url+"/rest/v1/rpc/hyper_authorize_pilot_sms",{
    method:"POST",headers:{apikey:key,Authorization:"Bearer "+key,"Content-Type":"application/json"},
    body:JSON.stringify({p_event_id:eventId,p_phone:phone}),signal:AbortSignal.timeout(1500)
  });
  if(!r.ok)throw Error("Authorization unavailable");
  const d=await r.json();
  return d?.allowed===true;
}
function buildOtpForm(cfg,phone,otp,environment){
  if(environment!=="1"&&environment!=="2")throw Error("Invalid provider environment");
  if(!/^\+201[0125][0-9]{8}$/.test(phone)||typeof otp!=="string"||!/^\d{6}$/.test(otp))throw Error("Invalid OTP request");
  return new URLSearchParams({environment,username:cfg.username,password:cfg.password,sender:cfg.sender,mobile:phone.slice(1),template:cfg.template,otp});
}
async function sendSmsMisr(cfg,phone,otp){
  const form=buildOtpForm(cfg,phone,otp,"1");
  const r=await fetch("https://smsmisr.com/api/OTP/",{method:"POST",headers:{"Content-Type":"application/x-www-form-urlencoded"},body:form,signal:AbortSignal.timeout(2500)});
  if(!r.ok)throw Error("Provider rejected request");
  const d=await r.json();
  if(String(d?.code)!==cfg.successCode||!d?.SMSID)throw Error("Provider did not accept OTP");
}
Deno.serve(async(req)=>{
  if(req.method!=="POST")return reply(405,"Method not allowed");
  const secret=Deno.env.get("SEND_SMS_HOOK_SECRET");
  if(!secret?.startsWith("v1,whsec_"))return reply(503,"SMS unavailable");
  let payload;
  try{
    const raw=await req.text();
    if(raw.length>32768)return reply(413,"Invalid request");
    payload=new Webhook(secret.slice("v1,whsec_".length)).verify(raw,Object.fromEntries(req.headers));
  }catch{return reply(401,"Invalid webhook");}
  const eventId=req.headers.get("webhook-id");
  const phone=normalizePhone(payload?.user?.phone);
  const otp=payload?.sms?.otp;
  if(!eventId||eventId.length>200||!phone||typeof otp!=="string"||!/^[0-9]{6}$/.test(otp))return reply(400,"Invalid request");
  const cfg=providerConfig();
  if(!cfg)return reply(503,"SMS provider not configured");
  try{
    if(!await authorize(eventId,phone))return reply(429,"SMS not available");
    await sendSmsMisr(cfg,phone,otp);
    return reply(200,"");
  }catch{
    // Do not log or return OTP, raw webhook payload, phone, or provider credentials.
    // No automatic retry after an ambiguous provider result.
    return reply(503,"SMS unavailable");
  }
});
