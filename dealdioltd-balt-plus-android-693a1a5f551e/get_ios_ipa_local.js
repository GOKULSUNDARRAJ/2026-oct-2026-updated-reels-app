// File: get_ios_ipa_local.js
// Usage: node get_ios_ipa_local.js [https://github.com/<OWNER>/<REPO>.git] [FLUTTER_SUBDIR]
const { execFileSync, execSync } = require('child_process');
const https = require('https');
const fs = require('fs');
const path = require('path');

const inspectMode = process.argv[2] === '--inspect';
const inspectRunId = inspectMode ? (process.argv[3] || '').trim() : '';
const repoUrlArg = inspectMode ? '' : (process.argv[2] || '');
const flutterSubdir = inspectMode ? 'balt_user_app' : (process.argv[3] || 'balt_user_app');
const localOutputFolder = path.resolve(process.cwd(), 'iOS-Build');

// 1. Resolve GitHub OWNER/REPO from argument or `origin` remote
let remoteUrl = repoUrlArg.trim();
if (!remoteUrl) {
  remoteUrl = execSync('git remote get-url origin', { encoding: 'utf8' }).trim();
} else {
  const remotes = execSync('git remote', { encoding: 'utf8' }).split(/\r?\n/);
  if (remotes.includes('ios_cloud')) {
    execFileSync('git', ['remote', 'set-url', 'ios_cloud', remoteUrl], { stdio: 'inherit' });
  } else {
    execFileSync('git', ['remote', 'add', 'ios_cloud', remoteUrl], { stdio: 'inherit' });
  }
}

const repoMatch = remoteUrl.match(/github\.com[:/]([^/]+\/[^/.]+)(?:\.git)?$/i);
if (!repoMatch) {
  console.error('Could not parse GitHub OWNER/REPO from URL:', remoteUrl);
  process.exit(1);
}
const repoSlug = repoMatch[1];
const remoteName = repoUrlArg.trim() ? 'ios_cloud' : 'origin';

// 2. Read version from pubspec.yaml (for versioned local filename)
let appVersion = 'latest';
const pubspecPath = path.resolve(process.cwd(), flutterSubdir, 'pubspec.yaml');
if (fs.existsSync(pubspecPath)) {
  const pubspec = fs.readFileSync(pubspecPath, 'utf8');
  const vMatch = pubspec.match(/^version:\s*([^\s#]+)/m);
  if (vMatch) appVersion = vMatch[1].trim();
}

// 3. Get GitHub token from Windows Git Credential Manager (or GITHUB_TOKEN env var)
let token = (process.env.GITHUB_TOKEN || '').trim();
if (!token) {
  const credOut = execFileSync('git', ['credential', 'fill'], {
    input: 'protocol=https\nhost=github.com\n\n',
    encoding: 'utf8',
  });
  const m = credOut.match(/password=([^\r\n]+)/);
  if (!m) {
    console.error('No GitHub token found. Sign in via git push once or set GITHUB_TOKEN.');
    process.exit(1);
  }
  token = m[1].trim();
}

// IMPORTANT: `useAuth` MUST become false on 302 redirects to Azure Blob Storage!
function ghGetJson(url, useAuth = true) {
  return new Promise((resolve, reject) => {
    const headers = {
      'User-Agent': 'local-ios-ipa-builder',
      'Accept': 'application/vnd.github+json',
    };
    if (useAuth) headers['Authorization'] = `Bearer ${token}`;
    https.get(url, { headers }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        return resolve(ghGetJson(res.headers.location, false));
      }
      let body = '';
      res.on('data', (d) => (body += d));
      res.on('end', () => {
        if (res.statusCode >= 400) {
          return reject(new Error(`HTTP ${res.statusCode}: ${body.slice(0, 300)}`));
        }
        try {
          resolve(JSON.parse(body));
        } catch (_) {
          resolve(body);
        }
      });
    }).on('error', reject);
  });
}

function ghDownloadFile(url, destPath, useAuth = true) {
  return new Promise((resolve, reject) => {
    const headers = {
      'User-Agent': 'local-ios-ipa-builder',
      'Accept': 'application/vnd.github+json',
    };
    if (useAuth) headers['Authorization'] = `Bearer ${token}`;
    https.get(url, { headers }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        // Strip Authorization header when following 302 redirect to Azure artifact storage
        return resolve(ghDownloadFile(res.headers.location, destPath, false));
      }
      if (res.statusCode >= 400) {
        return reject(new Error(`Artifact download failed: HTTP ${res.statusCode}`));
      }
      const file = fs.createWriteStream(destPath);
      res.pipe(file);
      file.on('finish', () => file.close(resolve));
      file.on('error', reject);
    }).on('error', reject);
  });
}

(async () => {
  if (inspectMode && inspectRunId) {
    const run = await ghGetJson(`https://api.github.com/repos/${repoSlug}/actions/runs/${inspectRunId}`);
    console.log('RUN:', JSON.stringify({ id: run.id, name: run.name, status: run.status, conclusion: run.conclusion, check_suite_id: run.check_suite_id }, null, 2));
    const jobs = await ghGetJson(`https://api.github.com/repos/${repoSlug}/actions/runs/${inspectRunId}/jobs`);
    console.log('JOBS:', JSON.stringify((jobs.jobs || []).map(j => ({ id: j.id, name: j.name, status: j.status, conclusion: j.conclusion, runner_name: j.runner_name, steps: j.steps })), null, 2));
    if (run.check_suite_id) {
      const checks = await ghGetJson(`https://api.github.com/repos/${repoSlug}/check-suites/${run.check_suite_id}/check-runs`);
      for (const cr of checks.check_runs || []) {
        const anns = await ghGetJson(`https://api.github.com/repos/${repoSlug}/check-runs/${cr.id}/annotations`);
        console.log('CHECK_RUN:', cr.name, cr.conclusion, JSON.stringify(anns, null, 2));
      }
    }
    process.exit(0);
  }

  // 4. Push current commit to ios-build branch to trigger Cloud macOS runner
  console.log(`Pushing HEAD to ${remoteName} (branch: ios-build)...`);
  execFileSync('git', ['push', remoteName, 'HEAD:ios-build', '--force'], { stdio: 'inherit' });
  const expectedSha = execSync('git rev-parse HEAD', { encoding: 'utf8' }).trim();
  console.log(`Waiting for GitHub Actions macOS build for commit ${expectedSha.slice(0, 7)} on ${repoSlug}...`);

  let runInfo = null;
  for (let attempt = 0; attempt < 25; attempt++) {
    const runs = await ghGetJson(`https://api.github.com/repos/${repoSlug}/actions/runs?branch=ios-build&per_page=5`);
    const found = (runs.workflow_runs || []).find((r) => r.head_sha === expectedSha);
    if (found) {
      runInfo = found;
      break;
    }
    await new Promise((r) => setTimeout(r, 4000));
  }

  if (!runInfo) {
    console.error('No GitHub Actions workflow run started. Confirm .github/workflows/ios-build.yml is committed.');
    process.exit(1);
  }
  console.log(`Build started: ${runInfo.html_url}`);

  // 5. Monitor build steps every 15s until completed
  while (true) {
    const run = await ghGetJson(`https://api.github.com/repos/${repoSlug}/actions/runs/${runInfo.id}`);
    const jobs = await ghGetJson(`https://api.github.com/repos/${repoSlug}/actions/runs/${runInfo.id}/jobs`);
    let stepName = '';
    const firstJob = jobs.jobs && jobs.jobs[0];
    if (firstJob && firstJob.steps) {
      const active = firstJob.steps.find((s) => s.status === 'in_progress');
      if (active) stepName = active.name;
    }
    const time = new Date().toTimeString().slice(0, 8);
    console.log(`[${time}] Status: ${run.status} | Step: ${stepName || '...'}`);

    if (run.status === 'completed') {
      if (run.conclusion !== 'success') {
        const failedStep = firstJob && firstJob.steps
          ? firstJob.steps.find((s) => s.conclusion === 'failure')
          : null;
        console.error(`Build failed (${run.conclusion}) at step: ${failedStep ? failedStep.name : 'unknown'}`);
        console.error(`Check logs at: ${runInfo.html_url}`);
        if (firstJob && firstJob.id) {
          try {
            const logText = await ghGetJson(`https://api.github.com/repos/${repoSlug}/actions/jobs/${firstJob.id}/logs`);
            if (typeof logText === 'string') {
              const tail = logText.split(/\r?\n/).slice(-80).join('\n');
              console.error('\n--- LAST 80 LOG LINES ---\n' + tail);
            }
          } catch (_) {}
        }
        process.exit(1);
      }

      // 6. Download & extract IPA directly into local ./iOS-Build/ folder!
      fs.mkdirSync(localOutputFolder, { recursive: true });
      const arts = await ghGetJson(`https://api.github.com/repos/${repoSlug}/actions/runs/${runInfo.id}/artifacts`);
      for (const art of arts.artifacts || []) {
        const zipPath = path.join(localOutputFolder, `${art.name}.zip`);
        console.log(`Downloading ${art.name} into local folder: ${localOutputFolder}...`);
        await ghDownloadFile(art.archive_download_url, zipPath);
        execFileSync('powershell', [
          '-NoProfile',
          '-Command',
          `Expand-Archive -Path '${zipPath}' -DestinationPath '${localOutputFolder}' -Force`,
        ], { stdio: 'inherit' });
        // Also save a version-stamped copy (e.g. BaltUserApp-1.0.0+5000-unsigned.ipa)
        const extractedIpas = fs.readdirSync(localOutputFolder).filter(
          (f) => f.endsWith('-unsigned.ipa') && !f.includes(appVersion)
        );
        for (const ipaFile of extractedIpas) {
          const base = ipaFile.replace(/-unsigned\.ipa$/, '');
          const versionedPath = path.join(localOutputFolder, `${base}-${appVersion}-unsigned.ipa`);
          fs.copyFileSync(path.join(localOutputFolder, ipaFile), versionedPath);
          console.log(`\nREADY IN LOCAL FOLDER:\n  -> ${versionedPath}\n  -> ${path.join(localOutputFolder, ipaFile)}`);
        }
      }
      process.exit(0);
    }
    await new Promise((r) => setTimeout(r, 15000));
  }
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
