const https = require('https');

function postReq(endpoint, params) {
  return new Promise((resolve) => {
    const postData = new URLSearchParams(params).toString();
    const url = new URL(endpoint);
    const options = {
      hostname: url.hostname,
      path: url.pathname,
      method: 'POST',
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        'Content-Length': Buffer.byteLength(postData)
      }
    };
    const req = https.request(options, (res) => {
      let data = '';
      res.on('data', d => data += d);
      res.on('end', () => {
        try { resolve(JSON.parse(data)); } catch (e) { resolve({ raw: data.slice(0, 500) }); }
      });
    });
    req.on('error', (e) => resolve({ error: e.message }));
    req.write(postData);
    req.end();
  });
}

async function test() {
  const res = await postReq('https://dealdio.com/ddapp_v3_test/getFreeDeals', {
    agentId: '11891',
    latitude: '51.5074',
    long: '-0.1278',
    offset: '0',
    count: '20'
  });
  console.log('Response keys:', Object.keys(res.response || {}));
  console.log('Response:', JSON.stringify(res.response, null, 2).slice(0, 1500));
  process.exit(0);
}
test();
