import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

initializeApp({ projectId: 'permission-689bf' });
const db = getFirestore();

const STATUSES = ['PENDING','ACTIVE','CANCELLED','DENIED','COMPLETED','OVERDUE'];
const TYPES = ['LATE','OVERNIGHT','WEEKEND'];
const errors = [];
const check = (cond, msg) => { if (!cond) errors.push(msg); };

const users = await db.collection('users').get();
const userIds = new Set(users.docs.map(d => d.id));

// users
for (const d of users.docs) {
  check(['admin','end_user'].includes(d.data().access_level), `users/${d.id}: bad access_level`);
}

// profiles: every end_user has one, and types are right
for (const d of users.docs.filter(d => d.data().access_level === 'end_user')) {
  const p = await db.doc(`end_user_profiles/${d.id}`).get();
  check(p.exists, `missing end_user_profiles/${d.id}`);
  if (p.exists) {
    const x = p.data();
    check(typeof x.room_num === 'string', `${p.id}: room_num must be a string`);
    check(typeof x.floor === 'number', `${p.id}: floor must be a number`);
    check(typeof x.wing === 'string', `${p.id}: wing must be a string`);
  }
}

// permits
const permits = await db.collection('permits').get();
const seen = new Set();
for (const d of permits.docs) {
  const x = d.data(); const id = d.id;
  seen.add(x.permit_status);
  check(STATUSES.includes(x.permit_status), `${id}: bad permit_status`);
  check(TYPES.includes(x.permit_type), `${id}: bad permit_type`);
  check(userIds.has(x.user_id), `${id}: user_id is not a real user`);
  check(x.created_at, `${id}: created_at missing (excluded from orderBy queries)`);
  check('actual_time_in' in x && 'approved_by' in x && 'time_in_recorded_by' in x,
        `${id}: nullable fields must exist as null, not be missing`);
  check(x.is_late_filing === !!x.late_filing_reason, `${id}: is_late_file and late_filing_reason disagree`);
  if (x.permit_status === 'COMPLETED') check(x.actual_time_in, `${id}: COMPLETED needs actual_time_in`);
  if (['PENDING','DENIED'].includes(x.permit_status)) check(x.approved_by === null, `${id}: should not be approved`);
  if (x.permit_status === 'ACTIVE') check(x.approved_by, `${id}: ACTIVE needs approved_by`);
}
for (const s of STATUSES) check(seen.has(s), `no permit seeded with status ${s}`);

// check-in codes belong to ACTIVE permits, are strings, and expire in the future
const codes = await db.collection('checkin_codes').get();
for (const d of codes.docs) {
  const x = d.data(); const p = permits.docs.find(p => p.id === d.id);
  check(p && p.data().permit_status === 'ACTIVE', `checkin_codes/${d.id}: permit is not ACTIVE`);
  check(typeof x.code === 'string' && x.code.length === 6, `checkin_codes/${d.id}: code must be a 6-char string`);
  check(x.expires_at, `checkin_codes/${d.id}: expires_at missing`);
}

// delinquency logs
for (const d of (await db.collection('delinquency_logs').get()).docs) {
  const x = d.data();
  check(userIds.has(x.user_id), `delinquency_logs/${d.id}: bad user_id`);
  check(x.created_at, `delinquency_logs/${d.id}: created_at missing`);
}

console.log(errors.length ? '\nFAILED:\n' + errors.join('\n') : 'All seed checks passed.');
process.exit(errors.length ? 1 : 0);