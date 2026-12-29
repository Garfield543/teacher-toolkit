// Netlify Lambda. 部署時只嵌入驗證摘要，配對碼與解密金鑰留在裝置上。
const {getStore}=require('@netlify/blobs');
const {createHash,timingSafeEqual}=require('node:crypto');
const reply=(statusCode,value={})=>({
  statusCode, headers:{'Content-Type':'application/json','Cache-Control':'private, no-store','X-Content-Type-Options':'nosniff'},
  body:JSON.stringify(value)
});
exports.handler=async event=>{
  const proof=event.headers['x-toolbox-proof'] || '';
  const digest=createHash('sha256').update(proof).digest();
  if(!timingSafeEqual(digest,Buffer.from(AUTH_DIGEST,'hex'))) return reply(401);
  try{
    // Lambda 相容介面需明確傳入未快取的讀取端點。
    const context=JSON.parse(Buffer.from(event.blobs,'base64').toString());
    const store=getStore({name:SYNC_BUCKET,consistency:'strong',
      region:context.primary_region,siteID:event.headers['x-nf-site-id'],token:context.token,
      edgeURL:context.url,uncachedEdgeURL:context.url_uncached
    });
    if(event.httpMethod==='GET'){
      const current=await store.getWithMetadata('classroom',{type:'json'});
      if(!current) return reply(200,{rev:null});
      if(event.headers['x-toolbox-rev']===current.etag) return reply(200,{rev:current.etag});
      return reply(200,{rev:current.etag,...current.data});
    }
    if(event.httpMethod!=='POST') return reply(405);
    if(!event.body || event.body.length>3000000) return reply(413);
    let body;
    try {body=JSON.parse(event.body)} catch {return reply(400)}
    const {rev,iv,payload}=body||{};
    if((rev!==null && (typeof rev!=='string'||!rev||rev.length>150||/[\r\n*]/.test(rev))) ||
       typeof iv!=='string'||!/^[a-zA-Z0-9+/]{16}$/.test(iv)||
       typeof payload!=='string'||payload.length<32||!/^[a-zA-Z0-9+/]+={0,2}$/.test(payload)) return reply(400);
    const updated=new Date().toISOString();
    // @netlify/blobs 10.7.10 的 setJSON 沒有轉交條件，需使用 set。
    const result=await store.set('classroom',JSON.stringify({iv,payload,updated}),rev===null?{onlyIfNew:true}:{onlyIfMatch:rev});
    if(!result.modified) return reply(409);
    if(!result.etag) return reply(503);
    return reply(200,{rev:result.etag,updated});
  }catch{return reply(503)}
};
