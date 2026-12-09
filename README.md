# Dorm Permit System

Web app for filing and managing dorm permits at Balay Gumamela. Residents file permits from their phones; staff review, track, and log them from a desktop.

## Table of Contents

- [Dorm Permit System](#dorm-permit-system)
	- [Table of Contents](#table-of-contents)
	- [Overview](#overview)
	- [Features](#features)
	- [Tech Stack](#tech-stack)
	- [Data Model](#data-model)
		- [Schema](#schema)
		- [Flow](#flow)
	- [Project Structure](#project-structure)
	- [Getting Started](#getting-started)
		- [Prerequisites](#prerequisites)
		- [Setup](#setup)
		- [Environment Variables](#environment-variables)
		- [Test Accounts](#test-accounts)
	- [Documentation](#documentation)
	- [Sprint Progress](#sprint-progress)
	- [Team](#team)
	- [Contributing](#contributing)
		- [Workflow](#workflow)
		- [Definition of Done (draft)](#definition-of-done-draft)
		- [Contract Stubs](#contract-stubs)
		- [Commit Messages](#commit-messages)
	- [Data Privacy](#data-privacy)
	- [License](#license)

## Overview

Short paragraph: the problem (paper permits, manual logs), who it's for (residents, dorm staff), and what the system replaces.

**Users**
| Role | Device | Access |
|---|---|---|
| Resident | Mobile | File, cancel, extend permits; view history and notifications; QR check in |
| Staff / Admin | Desktop | Approve permits, view logs, manage accounts, delinquency tracker, archives |

## Features

| #   | Feature                                                  | Status |
| --- | -------------------------------------------------------- | ------ |
| 1   | Remote permit filing                                     | ☐      |
| 2   | Resident and staff login (auto-generated accounts)       | ☐      |
| 3   | Role-based dashboards                                    | ☐      |
| 4   | Permit forms with OTP verification                       | ☐      |
| 5   | Deadline enforcement (flag after 6 PM)                   | ☐      |
| 6   | Permit logs (filter, search, staff override)             | ☐      |
| 7   | One active permit per day, cancel and extension requests | ☐      |
| 8   | Status notifications and reminders                       | ☐      |
| 9   | QR check in/out (one-time use)                           | ☐      |
| 10  | Delinquency tracker                                      | ☐      |
| 11  | Downloadable archive of past logs                        | ☐      |

## Tech Stack

| Layer         | Choice          |
| ------------- | --------------- |
| Frontend      | Flutter         |
| Backend       | Firebase        |
| Database      | Cloud Firestore |
| Auth / OTP    | _TBD_           |
| Notifications | _TBD_           |
| Hosting / CI  | _TBD_           |

## Data Model

_Firebase stores databases as collections and documents. No need for tables and normalization for the relationships of entities._

### Schema

```
users/{user_id}
	email, access_level: "end_user" | "admin"
	created_at: TIMESTAMP
	updated_at: TIMESTAMP
	deleted_at: TIMESTAMP | NULL

admin_profiles/{user_id}
	surname, given_name

end_user_profiles/{user_id}
	surname, given_name, display_photo, phone_num, room_num
	floor: INTEGER
	wing: "LOWER_GIRLS" | "UPPER_GIRLS" | "ANNEX_GIRLS" | "LOWER_BOYS" | "UPPER_BOYS"
	active_permits, permit_history, delinquency_count (QUERIES ONLY)

permits/{permit_id}
	user_id, surname, given_name, room_num
	full_name (derived from surname and given_name, for search and older readers)
	permit_type: "LATE" | "OVERNIGHT" | "WEEKEND"
	destination, purpose, emergency_contact_person, emergency_contact_num
	expected_time_in: TIMESTAMP
	actual_time_in: TIMESTAMP | NULL (set by admin recordTimeIn or by the student's submitCheckinCode)
	time_in_recorded_by: admin_id (only when an admin records the time-in)
	checkin_code_submitted: code the student submitted (only set on check-in)
	permit_status: "PENDING" | "ACTIVE" | "CANCELLED" | "COMPLETED" | "OVERDUE" | "DENIED"
	approved_by: admin_id | "system" (set to "system" when a PENDING permit is auto-denied)
	approved_at: TIMESTAMP | NULL (stays NULL on auto-deny)
	disapproval_reason: STRING | NULL ("Not reviewed before 12:00 AM" on auto-deny)
	qr_id: qr_id | NULL (NULL on creation)
	created_at: TIMESTAMP

checkin_codes/{permit_id}
	permit_id
	code: 6-digit string
	generated_by: admin_id
	expires_at: TIMESTAMP (clock.now() + 5 minutes)
	code_status, checkin_at, checkin_by: written as NULL, unused by the app
	code_status: "DONE" | "CANCELLED" | "EXPIRED" | NULL (enum, and NULL when unused)
	checkin_at: TIMESTAMP | NULL (NULL when unused)
	checkin_by: user_id | NULL (NULL when unused)
	
room_checks/{checkId}
	user_id, date: DATETIME
	present: BOOL
	has_permit: BOOL
	checked_by: admin_id>
	checked_at: TIMESTAMP | NULL

delinquency_logs/{delinquency_id}
	user_id, permit_id
	violation_type: "LATE CHECK IN" | "NO FILED PERMIT"
	violation_description
	reported_by: admin_id | NULL, created_at: TIMESTAMP | NULL
```

- Lower wings and ANNEX_GIRLS use floor 1; upper wings use floor 2. 
- Legacy profiles without wing remain unassigned until backfilled with verified assignments. 
- Room check sorts by numeric room, wing, then surname and excludes PENDING, DENIED, and CANCELLED permits.
- Auto-deny, expireStalePending() runs on an admin's device, and denies PENDING permits created before today's Manila midnight (UTC+8). It changes only permit_status, approved_by and disapproval_reason. 

### Summary of Rules and Flow

- A user can only have one profile– either as an admin or as an end user.
- An end user can have one PENDING and/or one ACTIVE permit.
- An admin user can approve or disapprove zero or many permits.
- An end user can have zero or many delinquencies.
- A permit can only have one valid code at a time.
<br>

__Helpers__
- `isAuthenticated`: signed in
- `isOwner(userId)`: signed-in user's ID == userId
- `isAdmin/isEndUser`: determines access_level of user's document
- `isValidPermit`: a new permit belongs to the caller, belongs to either of the permit_types, and automatically PENDING
- `isPermitOwner(permitId)`: check permit if it belongs to the caller
<br>

__Collections__
| Collection | Read | Create | Update | Delete
|---|---|---|---|---|
| `users` | owner or admin | admin-only, requested access_level is either end_user or admin | no one | admin-only, for end_user accounts |
| `admin_profiles` | admin-only | admin-only, if the user exists and is admin in access_level | admin owner | admin-only except for their own profile |
| `end_user_profiles` | owner or admin | admin-only, if user exists and is end_user in access_level | owner-only, for display_photo and phone_num only | admin-only |
| `permits` | owner or admin | end_user as PENDING | admin and/or owner (specs below) | admin-only |
| `checkin_codes` | admin-only | admin-only (specs below) | admin and/or owner (specs below) | no one |
| `delinquency_logs` | owner or admin | admin-only | admin-only | admin-only |

__Specifications of Rules for Permits and Checkin Codes__ <br>
__Permits__
- Admin: can set any valid permit_status, but cannot reassign the permit to another user
- Owner: can cancel on PENDING or ACTIVE permit changing only permit_status to CANCELLED; can complete an ACTIVE permit, change only permit_status to COMPLETED iff check-in code status IS DONE and permit's actual_time_in == checkin_at
<br>

__Checkin Codes__
- Admin: can create if permit is ACTIVE, code_status, checkin_at, and checkin_by are all null, and expires_at must be in the future; can update with cancel only on code_status
- Owner: can update code_status to DONE, checkin_at, and checkin_by 
<br>

### Firestore Indexes

The `permits` collection uses the following collection-scoped composite indexes, configured in `firestore.indexes.json`:

| Fields (in index order) | Purpose |
|---|---|
| `user_id` ASC, `created_at` DESC | Retrieve a dormer's permit history. |
| `permit_status` ASC, `created_at` ASC | Retrieve permits by status and filing date. |
| `permit_type` ASC, `expected_time_in` ASC, `created_at` ASC | Retrieve earlier WEEKEND and OVERNIGHT permits whose expected return extends into the selected room-check day. |

The room-check roster uses two real-time permit queries: one for filings within the selected Manila calendar day and one for earlier multi-day carryovers. Results are merged by permit document ID, then filtered using the existing eligibility logic. This avoids loading unrelated historical permits without changing security rules or permit eligibility.

Deploy the indexes from the project root:

```sh
firebase deploy --only firestore:indexes
```

Wait until the new index is enabled in the Firebase Console before using the carryover query against live Firestore. Retain existing indexes used by other queries; do not delete unfamiliar indexes during deployment without confirming they are no longer needed.

## Project Structure

```
permissiON
├── android/
├── ios/
├── assets/                 
│   ├── images/
│   ├── icons/
│   └── fonts/
├── build/                 
├── lib/                    
├── test/                  
├── .gitignore              
├── pubspec.yaml           
└── README.md                

```

## Getting Started

### Prerequisites

- _runtime and version_
- _database_

### Setup

```bash
git clone <repo-url>
cd <repo>
cp .env.example .env   # fill in values
# install dependencies
# run migrations / seed
# start dev server
```

### Environment Variables

| Variable           | Description                |
| ------------------ | -------------------------- |
| `DATABASE_URL`     | Database connection string |
| `OTP_PROVIDER_KEY` | Email/SMS provider key     |
| `JWT_SECRET`       | Session signing secret     |

### Test Accounts

| Role     | Username | Password |
| -------- | -------- | -------- |
| Resident | _seeded_ | _seeded_ |
| Admin    | _seeded_ | _seeded_ |

## Documentation

- [Software Specifications I - Interview Report & Project Proposal](https://docs.google.com/document/d/1sJFH7OkI7XbVuXOBWC1f7jiuwu5QSNnitTlRYMTITdc/edit?tab=t.0)
- [Software Specifications II - Requirements List & Validation Report](https://docs.google.com/document/d/1sJFH7OkI7XbVuXOBWC1f7jiuwu5QSNnitTlRYMTITdc/edit?tab=t.kt23onxkd7b)
- [PACT Analysis](https://docs.google.com/document/d/1sJFH7OkI7XbVuXOBWC1f7jiuwu5QSNnitTlRYMTITdc/edit?tab=t.c9z0pzict9xh)
- [Wireframes (Figma)](https://www.figma.com/design/GflfbKiRYpEubelCggKP6t/-CMSC-128--git2gether?node-id=21-2&p=f&t=76yiqz6goeVUMVay-0)

## Sprint Progress

| Sprint | Focus                              | Status      | Notes                                                                                                                           |
| ------ | ---------------------------------- | ----------- | ------------------------------------------------------------------------------------------------------------------------------- |
| 1      | Wireframes, data model, user flows | DONE | [User Stories](https://docs.google.com/spreadsheets/d/1ttPp9L5IGLKUVZ3a-sBnqR2AKmY9hZ4rxIdNRENLatc/edit?usp=sharingsprint-1.md) |
| 2      | Working end-to-end permit loop without QR or filters                              | In Progress     |                                                                                                                                 |
| 3      | _TBD_                              | Planned     |                                                                                                                                 |

## Team

| Name      | Role                     | Focus    |
| --------- | ------------------------ | -------- |
| De Guzman | Product Owner, Developer | Frontend |
| Cambel    | Scrum Master, Developer  | Frontend |
| Carreon   | Developer                | Backend  |
| Melicor   | Developer                | Backend  |
| Gelvezon  | Developer                | Backend  |

## Contributing

### Workflow

1. Pull `main`, then branch from it.
2. Code and commit using the commit convention below.
3. Push and open a PR. At least one other person must review and merge it.
4. Merge to `main`, delete the branch, repeat.

### Definition of Done (draft)

- [ ] Meets the user story's acceptance criteria
- [ ] Reviewed and approved by another person
- [ ] Local checks pass: `flutter analyze` and `flutter test`
- [ ] CI workflow (`.github/workflows/ci.yml`) is green
- [ ] PR template and README.md updated

### Contract Stubs
| Surface | Signature | Returns / throws |
|---|---|---|
| `AuthRepository.authStateStream` | existing | `Stream<AuthState>`: loading, signedOut, notSetUp, or signedIn |
| `AuthRepository.signIn` | `({email, password})` | `Future<void>`, throws `AuthFailure` on authentication errors |
| `AuthRepository.signOut` | existing | `Future<void>` |
| `PermitService.listenToAllPermits` | `()` | `Stream<List<PermitModel>>`, newest first |
| `PermitService.listenToPermit` | `(permitId)` | `Stream<PermitModel?>`, null if missing |
| `PermitService.listenToPendingPermits` | `()` | `Stream<List<PermitModel>>` |
| `PermitService.cancelPermit` | `(userId, permitId)` | `Future<void>`, `StateError` on invalid |
| `PermitService.recordTimeIn` | `(permitId, {at})` | `Future<void>`, `StateError` on invalid |
| `PermitModel` | `floor`, `isLateFiling`, `lateFilingReason`, `isLate`, `isOverdueAt(now)`, `isStalePendingAt(now)` | Real code with tests |
| `PermitService.isAfterFilingCutoff` | `static (now)` | Pure |
| `PermitService.createPermit` | `(permit, {lateReason})` | `lateReason` accepted, applied in #5 |
| `PermitService.recordTimeIn` | `(adminId, permitId, {at})` | Restored `adminId`, writes `time_in_recorded_by` |
| `PermitService.listenToAllPermits` | `({filter})` | Stub |
| `PermitService.listenToPendingPermits` | `()` | Stub |
| `PermitService.cancelPermit` | `(userId, permitId)` | Stub |
| `PermitService.extendPermit` | `(userId, permitId, newExpectedTimeIn)` | Stub |
| `PermitService.changePermitType` | `(userId, permitId, type)` | Stub |
| `PermitService.expireStalePending` | `()` | Stub |
| `DelinquencyService` | `listenToDelinquencies`, `listenToUserDelinquencies`, `flagPermit`, `resolve` | Stubs |
| `QrService` | `listenToQrForPermit`, `scan` | Stubs |
| `ArchiveService` | `exportPermitsCsv`, `deletePermits` | Stubs |
| `NotificationService` | `listenToNotifications`, `markRead` | Stubs |


- Each stub's doc comment names the issue that will implement it. The implementer removes the "stub" wording when the real code is implemented.
- Signatures assumed by the shells: `isAfterCutoff(DateTime)`, `onSubmit(String? lateReason)`, `onResolve(logId, note)`.

### Commit Messages

Format: `<type>: <short description>`

| Type       | Use for                                          | Example                                                   |
| ---------- | ------------------------------------------------ | --------------------------------------------------------- |
| `docs`     | Documentation                                    | `docs: explain the language's string escape rules`        |
| `feat`     | New features or functionality                    | `feat: scan string and number literals`                   |
| `refactor` | Restructuring without changing behavior          | `refactor: extract parser precedence helpers`             |
| `fix`      | Bug fixes and corrections                        | `fix: report an unterminated string at its starting line` |
| `ux`       | User experience, interface, or usability changes | `ux: include the token and line in syntax errors`         |
| `meta`     | Repo maintenance, build config, tooling          | `meta: pin the test harness version in GitHub Actions`    |
| `test`     | Adding or modifying tests                        | `test: add parser associativity cases`                    |

## Data Privacy

Resident personal information is handled in compliance with applicable data privacy regulations. Briefly state what is collected, why, and retention (archives are deleted with prior notice).

## License

_TBD (course project)_
