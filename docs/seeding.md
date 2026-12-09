# Seed Demo Data
Credentials (email + password)

_Disclaimer: This is only for seeding purposes to test the frontend and backend integration logic. Firestore rules and indexes are not yet considered for this seed due to time constraint and dependencies._

## Authentication
Create accounts in Firebase Console > Security > Authentication, or just search the Authentication in search tab.
<br>

## Bulk Seeding

__Files__ <br>
`seed/data/*.json` are the seed data.
`seed/seeder.mjs` is the seeder.
`seed/verify.mjs` is the test.
<br><br>

__Running the seeder emulator__
1. `firebase.json` should include the hosts and ports for emulators.
2. Run `flutter pub get`.
3. Run `firebase emulators:start --project permission-689bf` on root folder.
4. On another bash terminal, run 
```
export FIRESTORE_EMULATOR_HOST=127.0.0.1:8080
export FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
export SEED_PASSWORD="demoPass4All@GD!"
node seed/seeder.mjs
```
5. Ctrl + click the emulator suite UI `http://127.0.0.1:4000/` to check the information if correct. 
6. Run `node seed/verify.mjs` to verify before the actual seeding.
7. When previewing using seeds, use
 ```
flutter run -d chrome --dart-define=USE_EMULATOR=true
```
8. Unset it after use: `unset FIRESTORE_EMULATOR_HOST FIREBASE_AUTH_EMULATOR_HOST`.
<br>

__Actual seeding after verification__
1. Project settings > Service accounts > Generate new private key
2. Save it as `seed/serviceAccount.json`
3. Add it to `.gitignore`: `seed/serviceAccount.json` and `node_modules/`
4. Deploy rules and indexes (not yet implemented)
```
firebase use <project-id>
firebase deploy --only firestore:rules
firebase deploy --only firestore:indexes
```
5. Run the seeder
```
unset FIRESTORE_EMULATOR_HOST FIREBASE_AUTH_EMULATOR_HOST
export CONFIRM_REAL=yes
export SEED_PASSWORD="demoPass4All@GD!"
node seed/seeder.mjs
```


_Note: previously existing accounts who already set their passwords are not replaced by the demo password this seeder have. ENV handles the passwords for firebase. Password remains the same for them._
<br>

## Verification
1. Sign-in as each user
2. Confirm the correct home page (dormer or admin)
<br><br>

# Collections
## users/{uid}
| Doc ID | access_level |
|---|---|
| <admin uid> | admin |
| <dormer uid> | end_user |

| Field | Type | Example |
|---|---|---|
| email | string | veritylim@example.com |
| access_level | string | end_user
| created_at | server timestamp | 11/20/2026 11:40 |
| updated_at | null | MM/DD/YYYY HH:MM |
| deleted_at | null | MM/DD/YYYY HH:MM |

## end_user_profiles/{uid}
| Field | Type | Example |
|---|---|---|
| surname | string | Lim |
| given_name | string | Verity |
| phone_num | string | 09676767670 |
| room_num | string | 12 |
| wing | string | UPPER_WING |
| floor | int64 | 2 |
| created_at | server timestamp | 11/20/2026 11:40 |
| updated_at | null | MM/DD/YYYY HH:MM |
| deleted_at | null | MM/DD/YYYY HH:MM |

## admin_profiles/{uid}
| Field | Type | Example |
|---|---|---|
| surname | string | Admin |
| given_name | string | Balay Gumamela |
| created_at | server timestamp | 11/20/2026 11:40 |
| updated_at | null | MM/DD/YYYY HH:MM |
| deleted_at | null | MM/DD/YYYY HH:MM |

## permits/{permitId}
| Field | Type | Example |
|---|---|---|
| user_id | string | <dormer uid> |
| surname | string | Lim |
| given_name | string | Verity |
| room_num | string | 12 |
| wing | string | UPPER_WING |
| permit_type | string | WEEKEND |
| destination | string | Oton |
| purpose | string | Home |
| emergency_contact_person | string | Vill Aidjer Lim |
| emergency_contact_num | string | 09123456767 |
| expected_time_in | timestamp | 12/01/2026 10:00 AM |
| actual_time_in | null | MM/DD/YYYY HH:MM |
| permit_status | PENDING |
| approved_by | string | <admin uid> |
| approved_at | null | MM/DD/YYYY HH:MM |
| created_at | timestamp | MM/DD/YYYY HH:MM |
| is_late_filing | boolean | false |
| late_filing_reason | null | --- |

## checkin_codes/{permitId}
| Field | Type | Example |
|---|---|---|
| permit_id | string | <permit_id> |
| code | string | 123456 |
| generated_by | string | <admin_id> |
| code_status | string | DONE |
| checkin_at | null | MM/DD/YYYY HH:MM |
| checkin_by | null | <dormer uid> |
| expires_at | null | MM/DD/YYYY HH:MM |

## room_checks/{checkId}
| Field | Type | Example |
|---|---|---|
| user_id | string | <dormer uid> |
| date | timestamp | Manila YYYY-MM-DD |
| present | bool | true |
| has_permit | bool | false |
| checked_by | string | <admin_id> |
| checked_at | null | MM/DD/YYYY HH:MM

## delinquency_logs/{delinquencyId}
| Field | Type | Example |
|---|---|---|
| user_id | string | <dormer uid> |
| permit_id | nullable | <permitId> |
| violation_type | string | LATE CHECK IN |
| violation_description | string | Only entered the dorm premises beyond permit duration |
| created_at | null | MM/DD/YYYY HH:MM |
| reported_by | string | <admin name> |
