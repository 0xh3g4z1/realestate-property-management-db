# Real Estate / Property Management System

CNC 314 Database Systems mini project (E-JUST). A SQL Server database with 98 tables in 7 modules, sample data
(15,854 rows), 21 reports, views, synonyms and user control, plus a web GUI (Python Flask) that runs
SELECT, INSERT, UPDATE and DELETE on every table.

## What is in this repository

| Path | What it is |
|---|---|
| `sql/01_create_database.sql` | Creates the database `RealEstateDB`: 7 schemas, 98 tables, keys and constraints |
| `sql/02_sample_data.sql` | Loads the sample data (15,854 rows) |
| `sql/03_reports.sql` | The 21 reports (R#4): joins, outer joins, aggregates, set operators, subqueries, division |
| `sql/04_views_synonyms_security.sql` | 7 views, 13 synonyms, 5 roles, 5 demo users, and a permission self-test |
| `setup_database.ps1` | Runs the four scripts in order |
| `gui/` | The web GUI: `app.py`, the HTML templates and `requirements.txt` |

## Requirements (all free)

Windows 10 or 11, and:

| Software | Install command (PowerShell) |
|---|---|
| SQL Server 2022 Express | `winget install -e --id Microsoft.SQLServer.2022.Express` |
| ODBC Driver 18 for SQL Server | `winget install -e --id Microsoft.msodbcsql.18` |
| sqlcmd (command-line tool) | `winget install -e --id Microsoft.Sqlcmd` |
| Python 3.10 or newer (tested with 3.12) | `winget install -e --id Python.Python.3.12` |

The SQL Server installer opens a window: choose **Basic**. It installs the instance `SQLEXPRESS`.
Open a **new** PowerShell window after installing, so the new commands are found.
SQL Server Management Studio (SSMS) is optional; it is only needed to look at the database yourself.

## Setup

**1. Get the code**

```powershell
git clone <this repository's URL>
cd <repository folder>
```

(Or download it from GitHub with **Code → Download ZIP** and unzip it.)

**2. Create and load the database** (takes about a minute)

```powershell
powershell -ExecutionPolicy Bypass -File .\setup_database.ps1
```

It connects with your Windows account to `.\SQLEXPRESS`. For another server: `-Server "localhost"`.
Warning: it deletes and recreates `RealEstateDB` if it already exists.

The last step prints a table of 23 permission checks; every row should say `PASS`.

**3. Install the GUI's Python packages** (in a virtual environment, so nothing is installed system-wide)

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r gui\requirements.txt
```

**4. Run the GUI**

```powershell
.\.venv\Scripts\python.exe gui\app.py
```

Then open <http://127.0.0.1:5000> in a browser. Stop it with `Ctrl+C`.

If SQL Server is not `.\SQLEXPRESS`, set the server name first (in the same PowerShell window):

```powershell
$env:RE_SERVER = "localhost"
.\.venv\Scripts\python.exe gui\app.py
```

## Using the GUI

- **Home**: all tables, grouped by module, with row counts. Click one to browse it.
- **Browse, add, edit, delete**: every change runs as a parameterized SQL statement, and the page shows the statement it ran.
  When SQL Server refuses a change (a foreign key, CHECK, UNIQUE or NOT NULL rule), the page explains why.
- **Reports**: runs the 21 queries of `sql/03_reports.sql` live.
- **Acting as** (top of the sidebar): pick a demo user (Manager, Agent, Accountant, Maintenance coordinator, Viewer).
  Every statement then runs with that user's database permissions, so you can see SQL Server refuse what the role may not do.
- **Views, shortcuts and users**: the views, synonyms and every role's permissions.

## Security notes

- The GUI connects with **Windows Authentication**, so there is no database password in the code.
- All values are sent as query parameters (no SQL injection); table and column names come only from the database catalog.
- Forms are protected with a CSRF token. Passwords typed into the user-account table are stored as a salted PBKDF2-SHA256 hash.
- The GUI listens only on `127.0.0.1` (this computer). It is a course project, not hardened for the internet.
- The sample accounts in `people.USER_ACCOUNT` share a published demo password (see the header of `02_sample_data.sql`).
  They are fake accounts for the demo only; never reuse that password for anything real.

## Troubleshooting

| Problem | Fix |
|---|---|
| `sqlcmd was not found` | Install it (see Requirements) and open a new PowerShell window |
| `Login failed` or `server was not found` | Check SQL Server is running: `Get-Service 'MSSQL$SQLEXPRESS'`. Start it with `Start-Service 'MSSQL$SQLEXPRESS'` (as administrator) |
| `Data source name not found` in the GUI | Install ODBC Driver 18 (see Requirements) |
| `running scripts is disabled` | Use the `powershell -ExecutionPolicy Bypass -File ...` command shown above |
| The page looks plain, without styling | The styling (Bootstrap) loads from the internet; the GUI still works without it |
