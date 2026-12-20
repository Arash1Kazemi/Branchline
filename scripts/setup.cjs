const fs = require('node:fs');
const { randomBytes } = require('node:crypto');
const env = fs
  .readFileSync('.env.example', 'utf8')
  .replace(/PASSWORD=$/gm, () => 'PASSWORD=Bl9!' + randomBytes(24).toString('hex'));
fs.writeFileSync('.env', env, { flag: 'wx', mode: 0o600 });
console.log('Created local .env. Keep it private.');
