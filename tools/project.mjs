import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync, rmSync, renameSync } from 'node:fs';
import { dirname, resolve, delimiter } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
process.chdir(root);
const [action = 'view', ...args] = process.argv.slice(2);
const cache = 'build/project-map';
const stamp = cache + '/last.json';
const deps = resolve(cache, 'node_modules');
const bin = ['groma.md', 'backlog.md'].map(name => resolve(deps, name + '-windows-x64')).join(delimiter);
process.env.PATH = bin + delimiter + process.env.PATH;
const git = (...args) => execFileSync('git', args, { encoding:'utf8' }).trimEnd();
function run(name, ...args) {
  const command = resolve(deps, name + '.md-windows-x64', name + '.exe');
  if (!existsSync(command)) throw Error('Run tools/setup-project.ps1 first (Windows x64).');
  execFileSync(command, args, { stdio: 'inherit' });
}
const groma = (...args) => run('groma', ...args);

// Hash the actual working tree, including staged and untracked edits.
// Reverted changes and commits affecting only notes do not invalidate the map.
function snapshot() {
  const tracked = git('ls-files', '-z', '--cached', '--others', '--exclude-standard',
    '--', 'watch', 'server').split('\0');
  const files = [...new Set(tracked)].filter(f =>
    /\.(swift|tsx?|sql|ya?ml|json|plist|entitlements)$/i.test(f) && existsSync(f));
  const hash = createHash('sha256');
  for (const path of files.sort()) {
    hash.update(path).update('\0').update(createHash('sha256').update(readFileSync(path)).digest());
  }
  hash.update(readFileSync('tools/groma-config.json')).update(readFileSync('tools/project.mjs'));
  return { head: git('rev-parse','HEAD'), digest: hash.digest('hex'), files: files.length };
}

// A scan keeps removed components as ghosts. Recreate only our disposable
// map, keeping the previous copy until the new scan has succeeded.
function rebuild(state) {
  const map = '.groma';
  const previous = cache + '/previous';
  const marker = map + '/.vload-generated';
  if (existsSync(previous) || (existsSync(map) && !existsSync(marker)))
    throw Error('Existing map or interrupted rebuild. Inspect .groma and build/project-map/previous first.');
  if (existsSync(map)) renameSync(map, previous);
  try {
    mkdirSync(map);
    writeFileSync(marker, 'Generated from tools/project.mjs');
    const config = JSON.parse(readFileSync('tools/groma-config.json', 'utf8'));
    for (const scanner of config.scanners)
      scanner.source = resolve(deps, '@groma/scanner-' + scanner.id);
    writeFileSync(map + '/config.json', JSON.stringify(config, null, 2));
    writeFileSync(map + '/project.md', '---\ntype: Groma Project\ntitle: VLoad\ngroma:\n  profile: architecture\n---\n\n手表采集训练，iPhone 本地保存和复盘，Windows 备份默认关闭。\n');
    writeFileSync(map + '/index.md', '---\nokf_version: "0.2"\n---\n\n# Contents\n\n- [project.md](<project.md>)\n');
    groma('scan');
    groma('edit','vload','--description','Apple Watch 采集 → iPhone SQLite 主库 → 可选 Windows 备份');
    const links = [
      ['watch/WatchApp/WatchSessionStore.swift','watch/iOSApp/Services/WatchRelayBridge.swift','训练记录与离线补传','WatchConnectivity'],
      ['watch/iOSApp/ServerSyncClient.swift','server/src/index.ts','可选的局域网备份','HTTP']
    ];
    for (const [from,to,label,tech] of links)
      if (existsSync(from) && existsSync(to))
        groma('add','relation',from,to,'--description',label,'--technology',tech);
    if (snapshot().digest !== state.digest) throw Error('Inputs changed during scan. Retry.');
    writeFileSync(stamp + '.tmp', JSON.stringify(state));
    renameSync(stamp + '.tmp', stamp);
  } catch (error) {
    if (existsSync(marker)) rmSync(map,{recursive:true});
    if (existsSync(previous)) renameSync(previous,map);
    throw error;
  }
  if (existsSync(previous + '/.vload-generated')) rmSync(previous,{recursive:true});
}

function refresh(force) {
  const state = snapshot();
  const old = existsSync(stamp) ? JSON.parse(readFileSync(stamp, 'utf8')) : {};
  if (!force && old.digest === state.digest && existsSync('.groma/systems/vload/system.md') &&
      existsSync('.groma/.vload-generated') && existsSync('.groma/config.json') && existsSync('.groma/index.md')) {
    console.log('Cached map', old.head.slice(0, 8));
    return;
  }
  console.log('Scanning', state.files, 'inputs at', state.head.slice(0, 8));
  const lock = cache + '/refresh.lock';
  mkdirSync(lock);
  try {
    rebuild(state);
  } finally {
    rmSync(lock, {recursive:true});
  }
}

if (action === 'tasks') run('backlog', ...(args.length ? args : ['task','list','--plain']));
else if (['map','board','view','scan','rebuild'].includes(action)) {
  mkdirSync(cache,{recursive:true});
  refresh(action === 'rebuild');
  if (action === 'view') groma('view','--plain',...args);
  if (action === 'map') groma('web','--no-scan',...args);
  if (action === 'board') run('backlog','browser',...args);
} else throw Error('Use map, board, view [path], tasks, scan or rebuild.');
