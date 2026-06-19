# MUSE – Mobile-Integrated Universal Secure Evaluator

Final Year Project | University of Mysore School of Engineering  
Department of Computer Science & Design | 2025-26

---

## Project Overview

MUSE digitises physical answer scripts using a smartphone camera, encrypts them with Fernet symmetric encryption, stores them in Supabase cloud storage, and enables anonymous digital evaluation — eliminating physical logistics, evaluator bias, and manual totalling errors.

---

## Architecture

```
Flutter App (Android/iOS)
        │
        ▼ HTTPS JSON API
Flask Backend (Python)
  ├── Auth  (JWT + bcrypt)
  ├── Crypto Engine  (Fernet encryption / decryption)
  ├── PDF Handler  (PyPDF2 – split identity vs content)
  └── Supabase Client
          │
          ▼
Supabase Cloud
  ├── PostgreSQL  (users, subjects, scripts, audit_logs)
  └── Object Storage  (encrypted .enc files)
```

---

## User Roles

| Role | Interface | Capability |
|------|-----------|-----------|
| **Scanner** | Flutter mobile app | Scan barcode → capture pages → encrypt & upload |
| **Evaluator** | Flutter app (web/tablet) | View anonymised script → enter question marks → submit |
| **Manager** | Flutter app (web/tablet) | Create users, allocate scripts, monitor progress, export CSV results |

---

## Setup Instructions

### 1. Supabase Setup

1. Create a free project at [supabase.com](https://supabase.com)
2. Go to **SQL Editor** and run `database/schema.sql`
3. Go to **Storage** → **New Bucket** → Name: `scripts`, Access: **Private**
4. Copy your **Project URL** and **service_role** API key

### 2. Backend Setup

```bash
cd backend

# Create virtual environment
python3 -m venv venv
source venv/bin/activate      # Windows: venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt

# Configure environment
cp .env.example .env
# → Edit .env with your Supabase URL, service key, and secrets

# Seed the database (creates admin account + sample subjects)
python ../database/seed.py

# Start the server
python app.py
```

The backend starts on `http://0.0.0.0:5000`.

**Default admin credentials** (created by seed.py):
```
Email:    admin@muse.edu
Password: Admin@1234
```
> **Change the password immediately after first login** using the Change Password option.

### 3. Flutter App Setup

```bash
cd muse_app

# Get dependencies
/Users/macbook/flutter/bin/flutter pub get

# Configure backend URL
# Edit lib/services/api_service.dart → baseUrl
#   Android emulator:  http://10.0.2.2:5000/api
#   Physical device:   http://<your-machine-ip>:5000/api

# Run on Android
/Users/macbook/flutter/bin/flutter run

# Build APK
/Users/macbook/flutter/bin/flutter build apk --release
```

### 4. Android Permissions

Add to `android/app/src/main/AndroidManifest.xml` inside `<manifest>`:

```xml
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE"/>
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"/>
```

---

## Security Model

| Concern | Mechanism |
|---------|-----------|
| No self-registration | Only managers create accounts |
| Password storage | bcrypt hashing |
| Session | JWT (12-hour expiry) |
| Script anonymity | Identity (page 1) and content (pages 2+) stored separately with a UUID masking ID |
| Encryption at rest | Fernet symmetric encryption (AES-128-CBC + HMAC-SHA256) |
| Daily upload cap | 30 scripts per scanner per 24-hour window |
| Duplicate prevention | Barcode uniqueness enforced at upload |
| Evaluator access | Can only decrypt **content** files; identity file is blocked |
| Audit trail | Every significant action is logged to `audit_logs` |

---

## API Endpoints

| Method | Endpoint | Role |
|--------|----------|------|
| POST | `/api/auth/login` | All |
| POST | `/api/auth/change-password` | All |
| GET | `/api/scanner/stats` | Scanner |
| POST | `/api/scanner/upload` | Scanner |
| GET | `/api/evaluator/scripts` | Evaluator |
| GET | `/api/evaluator/script-pdf/<masking_id>` | Evaluator |
| POST | `/api/evaluator/submit/<script_id>` | Evaluator |
| GET | `/api/manager/users` | Manager |
| POST | `/api/manager/users` | Manager |
| PATCH | `/api/manager/users/<id>` | Manager |
| GET | `/api/manager/subjects` | All (authenticated) |
| POST | `/api/manager/subjects` | Manager |
| GET | `/api/manager/scripts` | Manager |
| GET | `/api/manager/scripts/unassigned` | Manager |
| POST | `/api/manager/allocate` | Manager |
| GET | `/api/manager/stats` | Manager |
| GET | `/api/manager/results?subject_code=XX` | Manager |
| GET | `/api/health` | Public |

---

## Project Structure

```
final_year_project/
├── backend/
│   ├── app.py                  # Flask application factory
│   ├── requirements.txt
│   ├── .env.example            # Environment template
│   ├── routes/
│   │   ├── auth.py             # Login, change-password
│   │   ├── scanner.py          # Upload, stats
│   │   ├── evaluator.py        # Script list, PDF serve, mark submit
│   │   └── manager.py          # Users, subjects, allocate, stats, export
│   └── utils/
│       ├── crypto_engine.py    # Fernet encrypt/decrypt
│       ├── pdf_handler.py      # PDF split (identity vs content)
│       └── supabase_client.py  # Shared Supabase client
├── muse_app/
│   └── lib/
│       ├── main.dart           # App entry point + auth gate
│       ├── theme/              # Light colour scheme
│       ├── models/             # UserModel, ScriptModel, SubjectModel
│       ├── services/           # AuthService (Provider), ApiService (HTTP)
│       ├── widgets/            # Reusable UI components
│       └── screens/
│           ├── login_screen.dart
│           ├── scanner/        # Home, barcode scan, page capture
│           ├── evaluator/      # Script list, grading (PDF + marks form)
│           └── manager/        # Dashboard, allocation, users, results
└── database/
    ├── schema.sql              # PostgreSQL table definitions + RLS
    └── seed.py                 # Creates admin account + sample subjects
```

---

## Team

| Name | USN |
|------|-----|
| Arya Cheluvaraj | 22SECD15 |
| Hruthik J | 22SECD30 |
| Partha S | 22SECD55 |
| Rishabh S | 22SECD66 |

**Faculty In-charge:** Mr. Karthik M N, Asst. Professor, Dept. of CS&D, MUSE, UOM
