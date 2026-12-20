const test = require('node:test');
const assert = require('node:assert/strict');
const endpoint = process.env.TEST_URL || 'http://127.0.0.1:14310';
async function get(path, status = 200) {
  const res = await fetch(endpoint + path);
  assert.equal(res.status, status, path);
  return res.json();
}
test('repository history contains only reachable commits and ordered parents', async () => {
  const data = await get('/api/repos/1');
  assert.equal(data.repos.length, 4);
  assert.deepEqual(data.repos.map((r) => r.owner), ['pars', 'kian', 'sara', 'pars']);
  assert.equal(data.repos[1].description, "Kian's fork of pars/rocket.");
  assert.deepEqual(data.people.map((p) => p.name).sort(), [
    'Kian Moradi', 'Mina Rahimi', 'Nika Hosseini', 'Omid Azadi', 'Reza Karimi', 'Sara Ahmadi',
  ]);
  assert.deepEqual([...new Set(data.commits.map((c) => c.author))].sort(), [
    'Nika Hosseini', 'Reza Karimi', 'Sara Ahmadi', 'Shirin Farhadi',
  ]);
  assert.equal(data.issues.find((i) => i.number === 3).author, 'kian');
  assert.equal(data.commits.length, 21);
  assert.equal(data.commits[0].files.length, 4);
  assert.equal(data.commits[1].parents.length, 2);
  assert.equal(data.commits.at(-1).parents.length, 0);
  assert.equal(data.issues.length, 4);
  assert.equal(data.issues.find((i) => i.number === 3).reviews.length, 4);
  assert.equal(data.people.find((p) => p.login === 'reza').permission, 'write');
  assert.ok(
    data.people
      .find((p) => p.login === 'reza')
      .teams.some((t) => t.name === 'Core' && t.inherited === 1 && t.permission === 'write'),
  );
  assert.equal(data.people.find((p) => p.login === 'mina').permission, 'triage');
  assert.equal(JSON.stringify(data).includes('@example'), false);
  for (const [id, count] of [
    [2, 13],
    [3, 2],
    [4, 1],
  ]) {
    const other = await get('/api/repos/' + id);
    assert.equal(other.commits.length, count);
    assert.equal(
      other.commits.some((c) => c.sha === data.commits[0].sha),
      false,
    );
  }
});
test('comparison follows both parents, not just first parent', async () => {
  const url = '/api/repos/1/compare?base=main&head=';
  const merged = await get(url + 'feature%2Ftelemetry');
  assert.equal(merged.ahead.length, 0);
  assert.equal(merged.behind, 3);
  const fix = await get(url + 'fix%2Fthrust');
  assert.equal(fix.ahead.length, 2);
  assert.equal(fix.behind, 6);
  assert.equal(fix.common.length, 40);
});
test('read-only merge preview enforces permissions and latest commit', async () => {
  const url = '/api/repos/1/pulls/3/preview?merger=';
  const before = await get(url + 'sara');
  assert.match(before[0].problem, /latest commit/);
  assert.deepEqual(await get(url + 'sara&approval=reza'), []);
  assert.deepEqual(await get(url + 'sara&approval=kian'), before);
  assert.deepEqual(await get(url + 'sara&approval=mina'), before);
  assert.match((await get(url + 'mina&approval=reza'))[0].problem, /write permission/);
  assert.deepEqual(await get(url + 'sara'), before);
});
test('missing or malformed inputs never return another sample', async () => {
  await get('/api/repos/5', 404);
  await get('/api/repos/1.1', 400);
  await get('/api/repos/1/compare?base=main', 400);
  await get('/api/repos/1/compare?base=main&head=experiment', 404);
  await get('/api/repos/1/pulls/3/preview?merger=unknown', 404);
  await get('/api/repos/1/pulls/3/preview?merger=sara&merger=kian', 400);
});
