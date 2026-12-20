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
  assert.equal(data.commits.length, 21);
  assert.equal(data.commits[0].files.length, 4);
  assert.equal(data.commits[1].parents.length, 2);
  assert.equal(data.commits.at(-1).parents.length, 0);
  assert.equal(data.issues.length, 4);
  assert.equal(data.issues.find((i) => i.number === 3).reviews.length, 4);
  assert.equal(data.people.find((p) => p.login === 'dave').permission, 'write');
  assert.ok(
    data.people
      .find((p) => p.login === 'dave')
      .teams.some((t) => t.name === 'Core' && t.inherited === 1 && t.permission === 'write'),
  );
  assert.equal(data.people.find((p) => p.login === 'erin').permission, 'triage');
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
  const before = await get(url + 'alice');
  assert.match(before[0].problem, /latest commit/);
  assert.deepEqual(await get(url + 'alice&approval=dave'), []);
  assert.deepEqual(await get(url + 'alice&approval=bob'), before);
  assert.deepEqual(await get(url + 'alice&approval=erin'), before);
  assert.match((await get(url + 'erin&approval=dave'))[0].problem, /write permission/);
  assert.deepEqual(await get(url + 'alice'), before);
});
test('missing or malformed inputs never return another sample', async () => {
  await get('/api/repos/5', 404);
  await get('/api/repos/1.1', 400);
  await get('/api/repos/1/compare?base=main', 400);
  await get('/api/repos/1/compare?base=main&head=experiment', 404);
  await get('/api/repos/1/pulls/3/preview?merger=unknown', 404);
  await get('/api/repos/1/pulls/3/preview?merger=alice&merger=bob', 400);
});
