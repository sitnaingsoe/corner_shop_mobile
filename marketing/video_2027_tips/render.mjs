import { spawn } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';

const CHROME_PATH = 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe';
const DIR = path.resolve('c:\\dev\\corner_shop_mobile\\marketing\\video_2027_tips');
const HTML_URL = 'file:///' + path.join(DIR, 'scene.html').replace(/\\/g, '/');
const VOICE_PATH = path.join(DIR, 'voiceover.m4a');
const OUT_MP4 = path.join(DIR, '2027_business_tips_9x16_with_voice.mp4');
const OUT_SRT = path.join(DIR, 'captions.srt');

const WIDTH = 1080;
const HEIGHT = 1920;
const FPS = 30;
const DURATION = 114.0;
const TOTAL_FRAMES = Math.round(DURATION * FPS);
const PORT = 9339;
const PREVIEW_ONLY = process.argv.includes('--preview');

const CAPTIONS = [
  { start: 0.0,   end: 5.2,   text: 'ဒါကတော့ ၂၀၂၇ စီးပွားရေး စိန်ခေါ်မှုတွေနဲ့ ကြိုတင်ပြင်ဆင်ထားသင့်တဲ့ အချက် ၄ ချက်ကို' },
  { start: 5.2,   end: 10.0,  text: 'လိုရင်းတိုရှင်း အနှစ်ချုပ် တင်ပြပေးမယ့် အစီအစဉ်ပဲ ဖြစ်ပါတယ် ခင်ဗျာ။' },
  { start: 10.0,  end: 15.8,  text: 'ခင်ဗျားတို့ သိတဲ့အတိုင်းပဲ လောင်စာဆီဈေးတွေ၊ သယ်ယူပို့ဆောင်ရေးစရိတ်တွေ ဆက်တိုက်တက်လာမယ့်' },
  { start: 15.8,  end: 20.5,  text: '၂၀၂၇ ရဲ့ စီးပွားရေး အကျပ်အတည်းကြီးထဲမှာ ကိုယ့်ရဲ့ အသေးစားလုပ်ငန်းလေးတွေ မပြိုလဲသွားအောင်' },
  { start: 20.5,  end: 25.0,  text: 'ဘယ်လို အသက်ဆက်မလဲဆိုတာက တကယ့်ကို အရေးကြီးတဲ့ ကိစ္စပါ။' },
  { start: 25.0,  end: 32.0,  text: 'ကဲ... ပထမဆုံး အရေးကြီးဆုံး အချက်ကတော့ ကိုယ့်လက်ထဲက ငွေသားကို တင်းတင်းကျပ်ကျပ် ထိန်းချုပ်ထားဖို့ပါပဲ။' },
  { start: 32.0,  end: 39.5,  text: 'မလိုအပ်တဲ့ စရိတ်တွေကို ချက်ချင်းလျှော့ချပါ။ အကြွေးရောင်းတာတွေ ခဏရပ်ပြီး အမြန်ငွေပြန်ပေါ်မယ့် ပစ္စည်းတွေကိုပဲ ဦးစားပေး စတော့တင်သင့်ပါတယ်။' },
  { start: 39.5,  end: 46.5,  text: 'ရေစီးအရမ်းသန်နေတဲ့ မြစ်ထဲမှာ လှေလှော်နေရသလိုပဲဆိုတော့ ကိုယ့်လက်ထဲက ငွေကို သေချာဆုပ်ကိုင်ထားမှ ရမှာပေါ့။' },
  { start: 46.5,  end: 50.8,  text: 'ဒုတိယအချက်ကတော့ ဈေးနှုန်းတွေကို ပုံမှန် ပြန်တွက်ချက်ဖို့ပါ။' },
  { start: 50.8,  end: 55.0,  text: 'ကုန်ကြမ်းနဲ့ သယ်ယူစရိတ်တွေ တက်လာတဲ့အခါ ဈေးကို ဖြည်းဖြည်းချင်း ချိန်ညှိဖို့ လိုပါတယ်။' },
  { start: 55.0,  end: 58.8,  text: 'တစ်ခါတည်း အများကြီး ဆောင့်တင်လိုက်ရင် ဖောက်သည်တွေ ထွက်ပြေးကုန်မှာ သေချာပေါက်ပဲလေ။' },
  { start: 58.8,  end: 63.0,  text: 'တတိယအချက်ကတော့ စာရင်းဇယားတွေကို ဒစ်ဂျစ်တယ်စနစ် ပြောင်းသုံးဖို့ပါ။' },
  { start: 63.0,  end: 68.0,  text: 'အရင်လို စာရွက်လေးတွေနဲ့ မှတ်နေရင် ပစ္စည်းပျောက်တာ၊ အရှုံးအမြတ် မသိတာတွေ ဖြစ်လာနိုင်ပါတယ်။' },
  { start: 68.0,  end: 76.2,  text: 'ဒါကြောင့် အရောင်းအဝယ်နဲ့ စတော့လက်ကျန်ကို အချိန်နဲ့တပြေးညီ တိတိကျကျ သိနိုင်ဖို့ POS ဆော့ဖ်ဝဲလ် တစ်ခုခုကို မဖြစ်မနေ စတင်အသုံးပြုသင့်နေပါပြီ။' },
  { start: 76.2,  end: 81.8,  text: 'စတုတ္ထ နောက်ဆုံးအချက်ကတော့ ဖောက်သည်တွေ ဝယ်နိုင်မယ့် ပုံစံကို ပြောင်းလဲရောင်းချပေးဖို့ပါ။' },
  { start: 81.8,  end: 88.2,  text: 'အထုပ်ကြီးတွေအစား တန်ဖိုးသင့် အထုပ်သေးလေးတွေ ခွဲထုတ်လိုက်တာက ရောင်းအားကို ဆက်ထိန်းထားနိုင်မယ့် နည်းလမ်းကောင်းတစ်ခုပါ။' },
  { start: 88.2,  end: 93.2,  text: 'ဒီလို လုပ်ငန်းစဉ်တွေအားလုံးကို အမှားအယွင်းမရှိ စနစ်တကျ စီမံချင်တယ်ဆိုရင်တော့' },
  { start: 93.2,  end: 99.6,  text: 'ကျွန်တော်တို့ Page Messenger ကနေတစ်ဆင့် POS ဆော့ဖ်ဝဲလ်ရဲ့ အခမဲ့ Demo ကို ဝင်ရောက်လေ့လာကြည့်ဖို့ ဖိတ်ခေါ်ချင်ပါတယ်။' },
  { start: 99.6,  end: 105.0, text: 'အချုပ်ပြောရရင်တော့ ၂၀၂၇ ရဲ့ စီးပွားရေး မုန်တိုင်းကြီးကို အောင်အောင်မြင်မြင် ကျော်ဖြတ်နိုင်ဖို့ဆိုတာ' },
  { start: 105.0, end: 114.0, text: 'ငွေကြေးနဲ့ ဈေးနှုန်းကို သတိထားစီမံပြီး ဒစ်ဂျစ်တယ်စနစ်သုံးကာ ဖောက်သည်တွေရဲ့ အကြိုက်နဲ့ လိုက်လျောညီထွေ ပြောင်းလဲသွားဖို့ပဲ ဖြစ်ပါတယ် ခင်ဗျာ။' }
];

function fmtSrtTime(sec) {
  const hrs = Math.floor(sec / 3600);
  const mins = Math.floor((sec % 3600) / 60);
  const secs = Math.floor(sec % 60);
  const ms = Math.round((sec - Math.floor(sec)) * 1000);
  return `${String(hrs).padStart(2,'0')}:${String(mins).padStart(2,'0')}:${String(secs).padStart(2,'0')},${String(ms).padStart(3,'0')}`;
}

function writeSrt() {
  const srt = CAPTIONS.map((c, idx) =>
    `${idx + 1}\n${fmtSrtTime(c.start)} --> ${fmtSrtTime(c.end)}\n${c.text}\n`
  ).join('\n');
  fs.writeFileSync(OUT_SRT, srt, 'utf8');
  console.log('Wrote SRT:', OUT_SRT);
}

class CDPClient {
  constructor(wsUrl) {
    this.wsUrl = wsUrl;
    this.nextId = 1;
    this.pending = new Map();
  }
  async connect() {
    this.ws = new WebSocket(this.wsUrl);
    await new Promise((resolve, reject) => {
      this.ws.addEventListener('open', resolve, { once: true });
      this.ws.addEventListener('error', reject, { once: true });
    });
    this.ws.addEventListener('message', (ev) => {
      const msg = JSON.parse(ev.data.toString());
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        if (msg.error) reject(new Error(JSON.stringify(msg.error)));
        else resolve(msg.result);
      }
    });
  }
  send(method, params = {}) {
    const id = this.nextId++;
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }
  close() {
    try { this.ws.close(); } catch {}
  }
}

async function waitForDebugger(port) {
  for (let i = 0; i < 60; i++) {
    try {
      const res = await fetch(`http://127.0.0.1:${port}/json/list`);
      if (res.ok) {
        const list = await res.json();
        const page = list.find(t => t.type === 'page' && t.webSocketDebuggerUrl);
        if (page) return page.webSocketDebuggerUrl;
      }
    } catch {}
    await new Promise(r => setTimeout(r, 200));
  }
  throw new Error('Timed out waiting for Chrome DevTools endpoint');
}

async function main() {
  writeSrt();
  const userDataDir = fs.mkdtempSync(path.join(os.tmpdir(), 'chrome-vid-'));
  const chrome = spawn(CHROME_PATH, [
    '--headless=new',
    '--no-sandbox',
    '--disable-gpu',
    '--hide-scrollbars',
    '--disable-background-timer-throttling',
    '--disable-renderer-backgrounding',
    '--allow-file-access-from-files',
    `--remote-debugging-port=${PORT}`,
    `--user-data-dir=${userDataDir}`,
    `--window-size=${WIDTH},${HEIGHT}`,
    'about:blank'
  ], { stdio: 'ignore' });

  let cdp;
  try {
    const wsUrl = await waitForDebugger(PORT);
    cdp = new CDPClient(wsUrl);
    await cdp.connect();

    await cdp.send('Page.enable');
    await cdp.send('Emulation.setDeviceMetricsOverride', {
      width: WIDTH,
      height: HEIGHT,
      deviceScaleFactor: 1,
      mobile: false
    });
    await cdp.send('Page.navigate', { url: HTML_URL });
    await new Promise(r => setTimeout(r, 1200));
    await cdp.send('Runtime.evaluate', {
      expression: 'document.fonts.ready.then(() => true)',
      awaitPromise: true
    });

    if (PREVIEW_ONLY) {
      const sampleTimes = [4.5, 42.0, 72.0, 111.0];
      for (let i = 0; i < sampleTimes.length; i++) {
        const t = sampleTimes[i];
        await cdp.send('Runtime.evaluate', { expression: `window.setTime(${t});` });
        await new Promise(r => setTimeout(r, 40));
        const { data } = await cdp.send('Page.captureScreenshot', { format: 'png' });
        const out = path.join(DIR, `preview_v2_${i + 1}.png`);
        fs.writeFileSync(out, Buffer.from(data, 'base64'));
        console.log('Saved preview:', out);
      }
      return;
    }

    console.log(`Rendering ${TOTAL_FRAMES} frames (${DURATION}s @ ${FPS}fps) with voiceover to ${OUT_MP4}...`);
    const ffmpeg = spawn('ffmpeg', [
      '-y',
      '-f', 'image2pipe',
      '-vcodec', 'mjpeg',
      '-framerate', String(FPS),
      '-i', 'pipe:0',
      '-i', VOICE_PATH,
      '-map', '0:v:0',
      '-map', '1:a:0',
      '-c:v', 'libx264',
      '-preset', 'medium',
      '-crf', '18',
      '-pix_fmt', 'yuv420p',
      '-c:a', 'aac',
      '-b:a', '192k',
      '-ac', '2',
      '-af', 'apad=pad_dur=0.6',
      '-shortest',
      '-movflags', '+faststart',
      OUT_MP4
    ], { stdio: ['pipe', 'inherit', 'inherit'] });

    const startMs = Date.now();
    for (let f = 0; f < TOTAL_FRAMES; f++) {
      const t = f / FPS;
      await cdp.send('Runtime.evaluate', { expression: `window.setTime(${t.toFixed(4)});` });
      const { data } = await cdp.send('Page.captureScreenshot', {
        format: 'jpeg',
        quality: 94
      });
      const buf = Buffer.from(data, 'base64');
      if (!ffmpeg.stdin.write(buf)) {
        await new Promise(resolve => ffmpeg.stdin.once('drain', resolve));
      }
      if (f % 240 === 0 || f === TOTAL_FRAMES - 1) {
        const pct = (((f + 1) / TOTAL_FRAMES) * 100).toFixed(1);
        const elapsed = ((Date.now() - startMs) / 1000).toFixed(1);
        console.log(`Frame ${f + 1}/${TOTAL_FRAMES} (${pct}%) — ${elapsed}s`);
      }
    }

    ffmpeg.stdin.end();
    await new Promise((resolve, reject) => {
      ffmpeg.on('close', code => code === 0 ? resolve() : reject(new Error(`ffmpeg exited ${code}`)));
    });
    console.log('Done! Video saved to:', OUT_MP4);
  } finally {
    if (cdp) cdp.close();
    try { chrome.kill(); } catch {}
    try { fs.rmSync(userDataDir, { recursive: true, force: true }); } catch {}
  }
}

main().catch(err => {
  console.error(err);
  process.exit(1);
});
