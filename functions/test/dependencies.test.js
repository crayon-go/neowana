import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const storageRequire = createRequire(require.resolve('@google-cloud/storage'));
const gaxiosRequire = createRequire(storageRequire.resolve('gaxios'));

test('official patched uuid preserves the CommonJS v4 API used by Storage gaxios', () => {
  const uuid = gaxiosRequire('uuid');
  assert.equal(gaxiosRequire('uuid/package.json').version, '11.1.1');
  assert.equal(uuid.validate(uuid.v4()), true);
  assert.throws(() => uuid.v3('fixture', uuid.v3.DNS, new Uint8Array(15)), RangeError);
});

test('gaxios multipart adapter works with patched uuid without making network requests', async () => {
  const { Gaxios } = storageRequire('gaxios');
  const response = await new Gaxios().request({
    url: 'http://127.0.0.1/never-contacted', method: 'POST',
    noProxy: ['127.0.0.1'], retry: false,
    multipart: [{ headers: { 'Content-Type': 'text/plain' }, content: 'synthetic-fixture' }],
    adapter: async (options) => {
      const type = options.headers['Content-Type'];
      assert.match(type, /^multipart\/related; boundary=[0-9a-f-]{36}$/);
      let body = '';
      for await (const chunk of options.body) body += chunk.toString();
      assert.ok(body.includes(type.split('boundary=')[1]));
      assert.ok(body.includes('synthetic-fixture'));
      return { data: 'ok', status: 200, statusText: 'OK', headers: {}, config: options };
    },
  });
  assert.equal(response.data, 'ok');
});
