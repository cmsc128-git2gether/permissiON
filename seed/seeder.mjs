import { initializeApp, cert } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, Timestamp, FieldValue } from 'firebase-admin/firestore';
import { readFileSync } from 'fs';
import { fileURLToPath } from 'url';
import path from 'path';

// for testing
const useEmulator = !!process.env.FIRESTORE_EMULATOR_HOST;
if (useEmulator && !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('Set FIREBASE_AUTH_EMULATOR_HOST too, or Auth calls go to the real service');
}

const dir = path.dirname(fileURLToPath(import.meta.url));

if (useEmulator) {
  initializeApp({ projectId: 'permission-689bf' });   // "demo-" prefix: can never hit a real project
                                                        // "--dart-define=USE_EMULATOR=true" ensures it only goes to localhost
} else {
  if (process.env.CONFIRM_REAL !== 'yes') {
    throw new Error('Refusing to seed the real project. Set CONFIRM_REAL=yes to proceed.');
  }
  initializeApp({
    credential: cert(
      JSON.parse(readFileSync(path.join(dir, 'serviceAccount.json'), 'utf8'))
    ),
  });
}

const auth = getAuth();
const db = getFirestore();

// password is handled in env
const PASSWORD = process.env.SEED_PASSWORD;
if (!PASSWORD || PASSWORD.length < 12) throw new Error('Set SEED_PASSWORD should be more than 12 characters');

// loading JSON files
const load = (name) => JSON.parse(readFileSync(path.join(dir, 'data', `${name}.json`), 'utf8'));

/* USER SEEDING SECTION
    seed/data/users.json contains the details of user account seeds
   
   ADMIN PROFILES SEED DATA
    seed/data/admin_profiles.json

   DORMER PROFILE SEED DATA
    seed/data/end_user_profiles.json 

   PERMIT SEED DATA
    seed/data/permits.json

   CHECKIN CODES SEED DATA
    seed/data/checkin_codes.json

   DELINQUENCY LOGS SEED DATA
    seed/data/delinquency_logs.json

   ROOM CHECKS SEED DATA
    seed/data/room_checks.json
*/


/* CREATION OF SEEDED DATA START
    reads the JSON files
    tries to find user by email before creating when user is not found in the document
*/
const uids = {};

async function ensureUser(email) {
    try {
        return await auth.getUserByEmail(email);
    } catch (e) {
        if (e.code !== 'auth/user-not-found') throw e;
        return await auth.createUser({ email, password: PASSWORD, emailVerified: true});
    }
}

// loads users.json
const users = load('users');
for (const user of users) uids[user.email] = (await ensureUser(user.email)).uid;

// resolve marker inputs in data, 
// e.g. $uid, $ts, $serverTimestamp, $minsFromNow
function resolve(v) {
    if (typeof v == 'string' && v.includes('$uid:')) {
        const email = v.slice(5);
        if (!uids[email]) throw new Error(`Unknown email in seed data: ${email}`);
        return uids[email];
    }

    if(Array.isArray(v)) return v.map(resolve);

    if (v && typeof v == 'object') {
        if ('$ts' in v) return Timestamp.fromDate(new Date(v.$ts));
        if ('$serverTimestamp' in v) return FieldValue.serverTimestamp();
        if ('$hoursFromNow' in v) return Timestamp.fromMillis(Date.now() + v.$hoursFromNow * 3600_000);
        if ('$minsFromNow' in v) return Timestamp.fromMillis(Date.now() + v.$minsFromNow * 60_000);
        return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, resolve(x)]));
    }
    return v;
}

// write in a batch in db
const batch = db.batch();

// USER CREATION
for (const user of users) {
    batch.set(db.doc(`users/${uids[user.email]}`), { 
        email: user.email,
        access_level: user.access_level,
        created_at: FieldValue.serverTimestamp(),
        updated_at: null,
        deleted_at: null,
    });
}

// COLLECTIONS CREATION
for (const column of ['end_user_profiles', 'admin_profiles', 'permits', 'checkin_codes', 'delinquency_logs', 'room_checks']) {
    let rows;
    try { rows = load(column); } catch { continue; }   // skip files that don't exist
        for (const row of rows) {
            batch.set(db.doc(`${column}/${resolve(row.id)}`), resolve(row.data));
        }
        console.log(column, rows.length);
    }

await batch.commit();
console.log('Seeded successfully.');
