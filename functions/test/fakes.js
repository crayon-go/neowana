import assert from 'node:assert/strict';
import { FieldValue } from 'firebase-admin/firestore';

const comparable = (value) => value instanceof Date ? value.getTime() : value;
const compare = (a, b) => a < b ? -1 : a > b ? 1 : 0;

class Reference {
  constructor(db, path) { this.db = db; this.path = path; this.id = path.split('/').at(-1); }
  collection(name) { return new Query(this.db, `${this.path}/${name}`); }
  async get() { return this.db.read(this); }
}

class Snapshot {
  constructor(ref, data) { this.ref = ref; this.id = ref.id; this.value = data; this.exists = data !== undefined; }
  data() { return structuredClone(this.value); }
}

class Query {
  constructor(db, path, options = {}) {
    this.db = db; this.path = path;
    this.options = { filters: [], order: '__name__', ...options };
  }
  copy(options) { return new Query(this.db, this.path, { ...this.options, ...options }); }
  doc(id) { return this.db.doc(`${this.path}/${id}`); }
  where(field, op, value) { return this.copy({ filters: [...this.options.filters, [field, op, value]] }); }
  orderBy(field) { return this.copy({ order: typeof field === 'string' ? field : '__name__' }); }
  limit(count) { return this.copy({ count }); }
  select() { return this.copy({ projected: true }); }
  startAfter(ref) { return this.copy({ cursor: ref.path }); }
  async get() { return this.db.read(this); }
}

// Serialized, atomic transactions implement only the Firestore surface used here.
// No SDK client, emulator, environment credentials, or network connections are created.
export class FakeFirestore {
  constructor() {
    this.documents = new Map(); this.commits = []; this.queryCount = 0;
    this.tail = Promise.resolve(); this.beforeCommit = null;
  }
  doc(path) { return new Reference(this, path); }
  collection(path) { return new Query(this, path); }
  collectionGroup(name) { return new Query(this, name, { group: true }); }
  seed(path, data = {}) { this.documents.set(path, structuredClone(data)); }
  data(path) { return structuredClone(this.documents.get(path)); }
  read(target) {
    if (target instanceof Reference) return new Snapshot(target, this.data(target.path));
    this.queryCount++;
    const { filters, order, count, cursor, projected, group } = target.options;
    let entries = [...this.documents].filter(([path, data]) => {
      const parts = path.split('/');
      if (group ? parts.at(-2) !== target.path
        : parts.slice(0, -1).join('/') !== target.path) return false;
      if (cursor && path <= cursor) return false;
      return filters.every(([field, op, value]) => {
        if (!(field in data)) return false;
        if (op === 'array-contains') return data[field].includes(value);
        if (op === '==') return data[field] === value;
        if (op === '<=') return comparable(data[field]) <= comparable(value);
        throw new Error('Unsupported fake operator');
      });
    });
    entries.sort(([a, av], [b, bv]) => order === '__name__' ? compare(a, b)
      : compare(comparable(av[order]), comparable(bv[order])) || compare(a, b));
    entries = entries.slice(0, count);
    const docs = entries.map(([path, data]) => new Snapshot(this.doc(path), projected ? {} : data));
    return { docs, size: docs.length, empty: docs.length === 0 };
  }
  async runTransaction(callback) {
    const previous = this.tail;
    let unlock;
    this.tail = new Promise((resolve) => { unlock = resolve; });
    await previous;
    const writes = [];
    const tx = {
      get: async (target) => {
        assert.equal(writes.length, 0, 'Firestore transactions require reads before writes');
        return this.read(target);
      },
      create: (ref, data) => writes.push({ kind: 'create', ref, data }),
      update: (ref, data) => writes.push({ kind: 'update', ref, data }),
      delete: (ref) => writes.push({ kind: 'delete', ref }),
    };
    try {
      const result = await callback(tx);
      await this.beforeCommit?.(writes);
      for (const { kind, ref } of writes) {
        if (kind === 'create') assert.equal(this.documents.has(ref.path), false);
        if (kind === 'update') assert.equal(this.documents.has(ref.path), true);
      }
      for (const { kind, ref, data } of writes) {
        if (kind === 'delete') { this.documents.delete(ref.path); continue; }
        const next = kind === 'create' ? {} : this.data(ref.path);
        for (const [key, value] of Object.entries(data)) {
          if (value?.isEqual?.(FieldValue.delete())) delete next[key];
          else next[key] = structuredClone(value);
        }
        this.documents.set(ref.path, next);
      }
      this.commits.push(writes);
      return result;
    } finally {
      unlock();
    }
  }
}

export class FakeAuth {
  constructor() {
    this.users = new Set(['target']); this.deleted = []; this.checked = [];
    this.onDelete = null; this.deleteError = null; this.getError = null;
    this.onGet = null;
    this.creationTime = new Date(1_799_999_000_000).toUTCString();
  }
  async deleteUser(uid) {
    this.deleted.push(uid);
    await this.onDelete?.(uid);
    if (this.deleteError) throw this.deleteError;
    if (!this.users.delete(uid)) throw { code: 'auth/user-not-found' };
  }
  async getUser(uid) {
    this.checked.push(uid);
    if (this.getError) throw this.getError;
    if (!this.users.has(uid)) throw { code: 'auth/user-not-found' };
    const user = { uid, metadata: { creationTime: this.creationTime } };
    await this.onGet?.(uid);
    return user;
  }
}
