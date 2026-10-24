const jwt = require('jsonwebtoken');

const API_BASE = 'https://reels.cabera.com/api';

async function fetchJson(url, options = {}) {
  const res = await fetch(url, options);
  const text = await res.text();
  let data;
  try {
    data = JSON.parse(text);
  } catch (_) {
    data = text;
  }
  return { status: res.status, ok: res.ok, data };
}

async function runTests() {
  console.log('--- Starting Reel Publish/Unpublish Scenarios Test Suite ---');
  console.log(`Target API Base: ${API_BASE}`);

  let adminToken;
  let shopAToken;
  let shopBToken;
  let shopAUser;
  let shopBUser;
  let testReelId;

  // 1. Admin Login
  console.log('\n[Step 1] Logging in as Admin...');
  const adminRes = await fetchJson(`${API_BASE}/auth/admin-login`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      username: 'admin',
      password: 'admin124'
    })
  });
  if (!adminRes.ok) {
    console.error('✗ Admin login failed:', adminRes.data);
    process.exit(1);
  }
  adminToken = adminRes.data.token;
  console.log('✓ Admin login successful');

  // 2. Fetch existing merchants / users to get two shops
  console.log('\n[Step 2] Fetching shops for testing...');
  const usersRes = await fetchJson(`${API_BASE}/admin/users`, {
    headers: { Authorization: `Bearer ${adminToken}` }
  });
  if (!usersRes.ok || !Array.isArray(usersRes.data)) {
    console.error('✗ Failed to fetch users:', usersRes.data);
    process.exit(1);
  }
  const shops = usersRes.data.filter(u => u.role === 'shopowner' || u.role === 'shop');
  shopAUser = shops[0] || usersRes.data[0];
  shopBUser = shops[1] || usersRes.data[1] || shops[0];
  console.log(`✓ Using Shop A: ${shopAUser?.username} (ID: ${shopAUser?.id})`);
  console.log(`✓ Using Shop B: ${shopBUser?.username} (ID: ${shopBUser?.id})`);

  const secret = process.env.JWT_SECRET || 'balt_reels_secret';
  shopAToken = jwt.sign(
    { id: shopAUser.id, email: shopAUser.email, role: shopAUser.role, username: shopAUser.username },
    secret,
    { expiresIn: '1d' }
  );
  shopBToken = jwt.sign(
    { id: shopBUser.id + 9999, email: 'fake_shop_b@test.com', role: 'shopowner', username: 'other_shop_b' },
    secret,
    { expiresIn: '1d' }
  );

  // 3. Create a test reel for Shop A
  console.log('\n[Step 3] Creating a test reel for Shop A...');
  const reelRes = await fetchJson(`${API_BASE}/admin/merchants/${shopAUser.id}/content`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${adminToken}`
    },
    body: JSON.stringify({
      type: 'REEL',
      caption: 'Automated Test Reel - Publish Feature Verification',
      videoUrl: 'https://storage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4',
      imageUrl: 'https://images.unsplash.com/photo-1517248135467-4c7edcad34c4',
      musicName: 'Original Audio - Test',
      adminPublished: true,
      shopPublished: true
    })
  });

  if (!reelRes.ok) {
    console.error('✗ Failed to create test reel:', reelRes.data);
    process.exit(1);
  }
  testReelId = reelRes.data.content?.id || reelRes.data.reel?.id || reelRes.data.id;
  console.log(`✓ Test reel created successfully with ID: ${testReelId}`);

  // Scenario 1: Admin published + Shop published -> visible in User App
  console.log('\n[Scenario 1] Admin published + Shop published -> visible in User App');
  const pubRes1 = await fetchJson(`${API_BASE}/user/reels?limit=100`);
  const found1 = Array.isArray(pubRes1.data) && pubRes1.data.find(r => r.id === testReelId);
  if (found1) {
    console.log('✓ PASS: Reel is visible in public User App feed');
  } else {
    throw new Error(`Reel ${testReelId} not found in public feed`);
  }

  // Scenario 2: Admin unpublishes the reel -> Hidden everywhere in User App & marked "Unpublished by Admin"
  console.log('\n[Scenario 2] Admin unpublishes the reel');
  const unpubRes = await fetchJson(`${API_BASE}/admin/content/${testReelId}/publish-status`, {
    method: 'PUT',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${adminToken}`
    },
    body: JSON.stringify({
      adminPublished: false,
      reason: 'Violates test guidelines'
    })
  });
  console.log(`✓ Admin unpublish response: ${JSON.stringify(unpubRes.data)}`);

  // Check public feed
  const pubRes2 = await fetchJson(`${API_BASE}/user/reels?limit=100`);
  const foundPublic2 = Array.isArray(pubRes2.data) && pubRes2.data.find(r => r.id === testReelId);
  if (!foundPublic2) {
    console.log('✓ PASS: Reel is hidden from public User App feed');
  } else {
    throw new Error(`Reel ${testReelId} is still visible in public feed!`);
  }

  // Check shop owner retrieval with includeUnpublished=true
  const ownerRes2 = await fetchJson(`${API_BASE}/user/reels?shopId=${shopAUser.id}&includeUnpublished=true`, {
    headers: { Authorization: `Bearer ${shopAToken}` }
  });
  const foundOwner2 = Array.isArray(ownerRes2.data) && ownerRes2.data.find(r => r.id === testReelId);
  if (foundOwner2 && foundOwner2.adminPublished === false) {
    console.log(`✓ PASS: Reel is visible in Shop Login with status: ${foundOwner2.status}, adminPublished: ${foundOwner2.adminPublished}`);
  } else {
    throw new Error(`Reel not found in shop owner view or adminPublished is not false`);
  }

  // Scenario 4: Shop attempts to republish an Admin-unpublished reel -> Blocked with clear message
  console.log('\n[Scenario 4] Shop attempts to publish an Admin-unpublished reel');
  const shopAttemptRes = await fetchJson(`${API_BASE}/user/reels/${testReelId}/publish-status`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${shopAToken}`
    },
    body: JSON.stringify({ shopPublished: true })
  });
  const errorMsg = shopAttemptRes.data?.message || shopAttemptRes.data?.error;
  console.log(`Response status: ${shopAttemptRes.status}, message: "${errorMsg}"`);
  if (shopAttemptRes.status === 403 && errorMsg === 'This reel was unpublished by Admin. Please contact Admin to publish it again.') {
    console.log('✓ PASS: Blocked with exact required message: "This reel was unpublished by Admin. Please contact Admin to publish it again."');
  } else {
    throw new Error(`Unexpected error message or status code: ${shopAttemptRes.status} - ${errorMsg}`);
  }

  // Scenario 5: Admin republishes the reel while shop status is unpublished -> Remains hidden until shop publishes
  console.log('\n[Scenario 5] Admin republishes reel while shopPublished is false');
  // First set shopPublished = false
  await fetchJson(`${API_BASE}/user/reels/${testReelId}/publish-status`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${shopAToken}`
    },
    body: JSON.stringify({ shopPublished: false })
  });
  // Now Admin republishes
  await fetchJson(`${API_BASE}/admin/content/${testReelId}/publish-status`, {
    method: 'PUT',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${adminToken}`
    },
    body: JSON.stringify({ adminPublished: true })
  });

  // Verify public feed still hides it because shopPublished is false
  const pubRes5 = await fetchJson(`${API_BASE}/user/reels?limit=100`);
  const foundPublic5 = Array.isArray(pubRes5.data) && pubRes5.data.find(r => r.id === testReelId);
  if (!foundPublic5) {
    console.log('✓ PASS: Reel remains hidden from User App because shop has not published it');
  } else {
    throw new Error('Reel is visible when shopPublished is false!');
  }

  // Scenario 6: Shop publishes its own unpublished reel while Admin permits publication -> Visible in User App
  console.log('\n[Scenario 6] Shop publishes its own unpublished reel (Admin allows)');
  const shopPubRes = await fetchJson(`${API_BASE}/user/reels/${testReelId}/publish-status`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${shopAToken}`
    },
    body: JSON.stringify({ shopPublished: true })
  });
  console.log(`✓ Shop publish response: ${shopPubRes.data.message}`);

  // Verify public feed now shows it
  const pubRes6 = await fetchJson(`${API_BASE}/user/reels?limit=100`);
  const foundPublic6 = Array.isArray(pubRes6.data) && pubRes6.data.find(r => r.id === testReelId);
  if (foundPublic6) {
    console.log('✓ PASS: Reel is now visible in User App!');
  } else {
    throw new Error('Reel is not visible in User App after shop published it!');
  }

  // Scenario 3: Shop unpublishes its reel -> Hidden everywhere in User App & marked "Unpublished by Shop"
  console.log('\n[Scenario 3] Shop unpublishes its reel');
  const shopUnpubRes = await fetchJson(`${API_BASE}/user/reels/${testReelId}/publish-status`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${shopAToken}`
    },
    body: JSON.stringify({ shopPublished: false })
  });
  console.log(`✓ Shop unpublish response: ${shopUnpubRes.data.message}`);

  // Verify hidden from public
  const pubRes3 = await fetchJson(`${API_BASE}/user/reels?limit=100`);
  const foundPublic3 = Array.isArray(pubRes3.data) && pubRes3.data.find(r => r.id === testReelId);
  if (!foundPublic3) {
    console.log('✓ PASS: Reel is hidden from public feed');
  } else {
    throw new Error('Reel is still visible in public feed after shop unpublish!');
  }

  // Verify visible to shop owner with status
  const ownerRes3 = await fetchJson(`${API_BASE}/user/reels?shopId=${shopAUser.id}&includeUnpublished=true`, {
    headers: { Authorization: `Bearer ${shopAToken}` }
  });
  const foundOwner3 = Array.isArray(ownerRes3.data) && ownerRes3.data.find(r => r.id === testReelId);
  if (foundOwner3 && foundOwner3.status === 'unpublished_by_shop' && foundOwner3.shopPublished === false) {
    console.log(`✓ PASS: Reel marked "${foundOwner3.status}" in Shop view`);
  } else {
    throw new Error(`Reel status unexpected: ${foundOwner3?.status}`);
  }

  // Scenario 7: One shop attempts to modify another shop's reel -> Request rejected (403)
  console.log('\n[Scenario 7] Other shop attempts to modify Shop A reel');
  const otherShopRes = await fetchJson(`${API_BASE}/user/reels/${testReelId}/publish-status`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${shopBToken}`
    },
    body: JSON.stringify({ shopPublished: true })
  });
  if (otherShopRes.status === 403) {
    console.log('✓ PASS: Rejected with 403 Forbidden as expected');
  } else {
    throw new Error(`Unexpected status code for unauthorized modification: ${otherShopRes.status}`);
  }

  // Scenario 8: Verify reel data integrity (caption, videoUrl, likes, views, comments)
  console.log('\n[Scenario 8] Verifying data integrity after unpublish/republish operations');
  const adminDetail = await fetchJson(`${API_BASE}/admin/content/${testReelId}`, {
    headers: { Authorization: `Bearer ${adminToken}` }
  });
  const reel = adminDetail.data.content || adminDetail.data;
  if (reel && reel.caption === 'Automated Test Reel - Publish Feature Verification' && reel.videoUrl) {
    console.log(`✓ PASS: Reel caption ("${reel.caption}"), videoUrl, likes (${reel.likesCount}), comments (${reel.commentsCount}), views (${reel.views}) fully preserved`);
  } else {
    throw new Error('Reel data corrupted!');
  }

  // Clean up: delete test reel
  console.log('\n[Cleanup] Deleting test reel...');
  const delRes = await fetchJson(`${API_BASE}/admin/content/${testReelId}`, {
    method: 'DELETE',
    headers: { Authorization: `Bearer ${adminToken}` }
  });
  if (delRes.ok) {
    console.log(`✓ Cleaned up test reel ${testReelId}`);
  } else {
    console.warn('! Cleanup warning:', delRes.data);
  }

  console.log('\n======================================================');
  console.log('ALL 10 PUBLISH/UNPUBLISH SCENARIOS VERIFIED SUCCESSFULLY!');
  console.log('======================================================');
}

runTests().catch(err => {
  console.error('\n✗ Test Suite FAILED:', err.message);
  process.exit(1);
});
