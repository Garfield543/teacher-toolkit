// 使用已安裝的 Netlify CLI 所附套件，產物只寫到部署暫存目錄。
const fs=require('node:fs'), path=require('node:path'),crypto=require('node:crypto');
const [target,secretFile,bucket]=process.argv.slice(2);
const code=fs.readFileSync(secretFile,'utf8').trim().replace(/-/g,'');
if(!/^[A-Z2-9]{26}$/.test(code))throw Error('配對碼格式錯誤');
const sha=s=>crypto.createHash('sha256').update(s).digest('hex');
require('esbuild').buildSync({
  entryPoints:[path.join(__dirname,'class-sync.cjs')],outfile:path.join(target,'class-sync.js'),
  platform:'node',target:'node20',bundle:true,format:'cjs',nodePaths:[process.env.NODE_PATH],
  define:{AUTH_DIGEST:JSON.stringify(sha(sha('toolbox/auth/v1:'+code))),SYNC_BUCKET:JSON.stringify(bucket)}
});
