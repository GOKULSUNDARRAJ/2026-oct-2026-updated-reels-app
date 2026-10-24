/**
 * Comprehensive Automated Test Suite: Real-Time Shop Suspension, Deactivation,
 * Automatic Logout, Public Visibility Filtering, and Real-Time Event Broadcasting.
 */
const http = require('http');

const API_BASE = 'http://localhost:3001/api';

function request(url, options = {}) {
  return new Promise((resolve, reject) => {
    const parsed = new URL(url);
    const body = options.body ? (typeof options.body === 'string' ? options.body : JSON.stringify(options.body)) : null;
    const req = http.request({
      hostname: parsed.hostname,
      port: parsed.port,
      path: parsed.pathname + parsed.search,
      method: options.method || 'GET',
      headers: {
        'Content-Type': 'application/json',
        ...(body ? { 'Content-Length': Buffer.byteLength(body) } : {}),
        ...(options.headers || {})
      }
    }, res => {
      let data = '';
      res.on('data', chunk => data += chunk);
      res.on('end', () => {
        let json = null;
        try { json = JSON.parse(data); } catch (_) {}
        resolve({
          statusCode: res.statusCode,
          headers: res.headers,
          body: json || data
        });
      });
    });
    req.on('error', reject);
    if (body) req.write(body);
    req.end();
  });
}

function listenSSE(url, durationMs = 4000) {
  return new Promise((resolve) => {
    const parsed = new URL(url);
    const events = [];
    const req = http.request({
      hostname: parsed.hostname,
      port: parsed.port,
      path: parsed.pathname + parsed.search,
      method: 'GET',
      headers: {
        'Accept': 'text/event-stream'
      }
    }, res => {
      let buffer = '';
      res.on('data', chunk => {
        buffer += chunk.toString();
        const lines = buffer.split('\n');
        buffer = lines.pop(); // keep partial line
        let currentEvent = 'message';
        for (const line of lines) {
          const t = line.trim();
          if (t.startsWith('event:')) {
            currentEvent = t.substring(6).trim();
          } else if (t.startsWith('data:')) {
            const rawData = t.substring(5).trim();
            try {
              events.push({ event: currentEvent, data: JSON.parse(rawData) });
            } catch (_) {
              events.push({ event: currentEvent, data: rawData });
            }
            currentEvent = 'message';
          }
        }
      });
    });
    req.on('error', () => {});
    req.end();

    setTimeout(() => {
      try { req.destroy(); } catch (_) {}
      resolve(events);
    }, durationMs);
  });
}

async function runTests() {
  console.log('====================================================');
  console.log('🚀 RUNNING SHOP SUSPENSION & REAL-TIME EVENT TEST SUITE');
  console.log('====================================================\n');

  let passed = 0;
  let failed = 0;

  function assert(cond, desc, details = '') {
    if (cond) {
      console.log(`✅ [PASS] ${desc}`);
      passed++;
    } else {
      console.error(`❌ [FAIL] ${desc} ${details ? '(' + details + ')' : ''}`);
      failed++;
    }
  }

  try {
    // 1. Admin login
    const adminLoginRes = await request(`${API_BASE}/admin-login`, {
      method: 'POST',
      body: { username: 'admin', password: 'admin124' }
    });
    assert(adminLoginRes.statusCode === 200 && adminLoginRes.body.token, 'Admin login succeeds');
    const adminToken = adminLoginRes.body.token;

    // 2. Find or create a test shopowner
    const testEmail = 'realtime_susp_shop@test.com';
    const testUsername = 'susp_test_shop';
    const testPass = 'ShopPass123!';

    let testShop;
    const merchantsRes = await request(`${API_BASE}/admin/merchants`, {
      headers: { Authorization: `Bearer ${adminToken}` }
    });
    const existing = Array.isArray(merchantsRes.body?.merchants)
      ? merchantsRes.body.merchants.find(m => m.email === testEmail || m.username === testUsername)
      : null;

    if (existing) {
      testShop = existing;
      // Reset to active
      await request(`${API_BASE}/admin/merchants/${testShop.id}/status`, {
        method: 'PUT',
        headers: { Authorization: `Bearer ${adminToken}` },
        body: { status: 'active' }
      });
    } else {
      const createRes = await request(`${API_BASE}/admin/create-shopowner`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${adminToken}` },
        body: {
          username: testUsername,
          email: testEmail,
          password: testPass,
          category: 'Burgers & Fries',
          bio: 'Delicious test burgers'
        }
      });
      testShop = createRes.body.user;
    }
    assert(testShop && testShop.id, `Test shop ready: ID ${testShop.id} (@${testShop.username})`);

    // 3. Create a test reel for this shop so we can verify reel visibility filtering
    await request(`${API_BASE}/admin/merchants/${testShop.id}/content`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${adminToken}` },
      body: {
        type: 'REEL',
        caption: 'Special Burger Deal Reel',
        videoUrl: 'https://example.com/test_burger.mp4',
        imageUrl: 'https://example.com/test_burger.jpg',
        isPublished: true,
        adminPublished: true,
        shopPublished: true
      }
    });

    // 4. Test Scenario A: Active shop login & session check
    const activeLoginRes = await request(`${API_BASE}/auth/login`, {
      method: 'POST',
      body: { email: testEmail, password: testPass }
    });
    assert(activeLoginRes.statusCode === 200 && activeLoginRes.body.token, 'Active shop can log in with 200 OK');

    const verifyActiveRes = await request(`${API_BASE}/auth/verify-session`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${activeLoginRes.body.token}` },
      body: { userId: testShop.id, username: testUsername, email: testEmail }
    });
    assert(verifyActiveRes.statusCode === 200 && verifyActiveRes.body.valid === true, 'Active shop session verifies successfully');

    // 5. Check public visibility while Active
    const restResActive = await request(`${API_BASE}/auth/restaurants`);
    const foundInRestaurants = Array.isArray(restResActive.body) && restResActive.body.some(r => r.id === testShop.id);
    assert(foundInRestaurants, 'Active shop appears in public GET /restaurants listing');

    const reelsResActive = await request(`${API_BASE}/user/reels`);
    const foundInReels = Array.isArray(reelsResActive.body) && reelsResActive.body.some(r => r.userId === testShop.id);
    assert(foundInReels, 'Active shop content appears in public GET /user/reels feed');

    const shopDetailsActive = await request(`${API_BASE}/auth/shop/${testShop.id}`);
    assert(shopDetailsActive.statusCode === 200 && shopDetailsActive.body.id === testShop.id, 'Active shop details accessible via GET /auth/shop/:id');

    // 6. Test Scenario B: Admin suspends shop with real-time SSE listener
    console.log('\n--- Testing Real-Time Suspension & Event Broadcasting ---');
    const ssePromise = listenSSE(`${API_BASE}/auth/realtime-events?userId=${testShop.id}&username=${testUsername}`, 3500);

    // Wait 400ms for SSE to establish connection
    await new Promise(r => setTimeout(r, 400));

    const suspendRes = await request(`${API_BASE}/admin/merchants/${testShop.id}/status`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adminToken}` },
      body: {
        status: 'suspended',
        reason: 'Violation of Terms 4.2 - Promotional Policy'
      }
    });
    assert(suspendRes.statusCode === 200 && suspendRes.body.user.status === 'suspended', 'Admin PUT /merchants/:id/status successfully suspends account');

    const capturedEvents = await ssePromise;
    const hasAccountStatusEvent = capturedEvents.some(e =>
      e.event === 'account_status_changed' &&
      e.data?.status === 'suspended' &&
      e.data?.reason?.includes('Violation of Terms 4.2')
    );
    const hasShopStatusEvent = capturedEvents.some(e =>
      e.event === 'shop_status_changed' &&
      e.data?.status === 'suspended'
    );
    assert(hasAccountStatusEvent, 'Real-time SSE event "account_status_changed" was broadcast with status "suspended" and reason');
    assert(hasShopStatusEvent, 'Real-time SSE event "shop_status_changed" was broadcast to notify all user app screens');

    // 7. Verify suspended shop cannot log in
    const suspLoginRes = await request(`${API_BASE}/auth/login`, {
      method: 'POST',
      body: { email: testEmail, password: testPass }
    });
    assert(
      suspLoginRes.statusCode === 403 &&
      suspLoginRes.body.code === 'SHOP_ACCOUNT_SUSPENDED' &&
      suspLoginRes.body.message.includes('suspended by the administrator'),
      'Suspended shop login rejected with 403 and SHOP_ACCOUNT_SUSPENDED message'
    );

    // 8. Verify existing session is rejected on /verify-session
    const verifySuspRes = await request(`${API_BASE}/auth/verify-session`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${activeLoginRes.body.token}` },
      body: { userId: testShop.id, username: testUsername }
    });
    assert(
      verifySuspRes.statusCode === 403 &&
      verifySuspRes.body.code === 'SHOP_ACCOUNT_SUSPENDED',
      'Suspended shop session rejected with 403 SHOP_ACCOUNT_SUSPENDED'
    );

    // 9. Verify completely hidden from public listings & discovery
    const restResSusp = await request(`${API_BASE}/auth/restaurants`);
    const foundInRestSusp = Array.isArray(restResSusp.body) && restResSusp.body.some(r => r.id === testShop.id);
    assert(!foundInRestSusp, 'Suspended shop is COMPLETELY HIDDEN from public GET /restaurants');

    const reelsResSusp = await request(`${API_BASE}/user/reels`);
    const foundInReelsSusp = Array.isArray(reelsResSusp.body) && reelsResSusp.body.some(r => r.userId === testShop.id);
    assert(!foundInReelsSusp, 'Suspended shop content is COMPLETELY HIDDEN from public GET /user/reels');

    const shopDetailsSusp = await request(`${API_BASE}/auth/shop/${testShop.id}`);
    assert(
      shopDetailsSusp.statusCode === 404 && shopDetailsSusp.body.error === 'SHOP_UNAVAILABLE',
      'Direct GET /auth/shop/:id access blocked with 404 SHOP_UNAVAILABLE'
    );

    const userByNameSusp = await request(`${API_BASE}/auth/user-by-name/${testUsername}`);
    assert(
      userByNameSusp.statusCode === 404 && userByNameSusp.body.error === 'USER_UNAVAILABLE',
      'Direct GET /auth/user-by-name/:name blocked with 404 USER_UNAVAILABLE'
    );

    // 10. Verify Chat to suspended shop is rejected
    const chatSendSusp = await request(`${API_BASE}/chat/send`, {
      method: 'POST',
      body: {
        sender: 'regular_customer',
        receiver: testUsername,
        messageText: 'Hello are you open?'
      }
    });
    assert(
      chatSendSusp.statusCode === 403 && chatSendSusp.body.code === 'RECIPIENT_ACCOUNT_UNAVAILABLE',
      'Chat to suspended shop blocked with 403 RECIPIENT_ACCOUNT_UNAVAILABLE'
    );

    // 11. Test Scenario C: Admin deactivates shop
    console.log('\n--- Testing Deactivation ---');
    const deactRes = await request(`${API_BASE}/admin/merchants/${testShop.id}/status`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adminToken}` },
      body: {
        status: 'deactivated',
        reason: 'Temporary shop renovation'
      }
    });
    assert(deactRes.statusCode === 200 && deactRes.body.user.status === 'deactivated', 'Account status changed to deactivated');

    const deactLoginRes = await request(`${API_BASE}/auth/login`, {
      method: 'POST',
      body: { email: testEmail, password: testPass }
    });
    assert(
      deactLoginRes.statusCode === 403 &&
      deactLoginRes.body.code === 'SHOP_ACCOUNT_DEACTIVATED' &&
      deactLoginRes.body.message.includes('deactivated'),
      'Deactivated shop login rejected with 403 and SHOP_ACCOUNT_DEACTIVATED'
    );

    // 12. Test Scenario D: Reactivation
    console.log('\n--- Testing Reactivation ---');
    const reactivateRes = await request(`${API_BASE}/admin/merchants/${testShop.id}/status`, {
      method: 'PUT',
      headers: { Authorization: `Bearer ${adminToken}` },
      body: { status: 'active' }
    });
    assert(reactivateRes.statusCode === 200 && reactivateRes.body.user.status === 'active', 'Account status reactivated to active');

    const reactLoginRes = await request(`${API_BASE}/auth/login`, {
      method: 'POST',
      body: { email: testEmail, password: testPass }
    });
    assert(reactLoginRes.statusCode === 200 && reactLoginRes.body.token, 'Reactivated shop can log in again');

    const restResReactivated = await request(`${API_BASE}/auth/restaurants`);
    const foundInRestReactivated = Array.isArray(restResReactivated.body) && restResReactivated.body.some(r => r.id === testShop.id);
    assert(foundInRestReactivated, 'Reactivated shop is visible again in public GET /restaurants');

    console.log('\n====================================================');
    console.log(`TEST RESULTS: ${passed} PASSED, ${failed} FAILED`);
    console.log('====================================================');

    process.exit(failed > 0 ? 1 : 0);
  } catch (err) {
    console.error('Unhandled test exception:', err);
    process.exit(1);
  }
}

runTests();
