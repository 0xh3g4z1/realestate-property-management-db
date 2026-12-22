"""Real Estate / Property Management System - Flask GUI over SQL Server (CNC 314 bonus: all DML statements).

One generic screen serves every table. It reads the database's own catalog (sys.tables, sys.columns,
keys, foreign keys, CHECK constraints) and builds SELECT, INSERT, UPDATE and DELETE from it.

Security:
- Every value goes to SQL Server as a ? parameter, never pasted into the SQL text.
- Schema, table and column names are taken only from the catalog (an allow-list), never from the request.
- Windows Authentication: no password in code or config. Forms carry a CSRF token.

Run:  python app.py   then open http://127.0.0.1:5000
Settings (optional environment variables): RE_SERVER (default .\\SQLEXPRESS), RE_DATABASE (default RealEstateDB).
"""
import hashlib
import hmac
import math
import os
import re
from datetime import date, datetime, time
from decimal import Decimal

import pyodbc
from flask import Flask, abort, flash, redirect, render_template, request, session, url_for

SERVER = os.environ.get("RE_SERVER", r".\SQLEXPRESS")
DATABASE = os.environ.get("RE_DATABASE", "RealEstateDB")
CONN_STR = (f"DRIVER={{ODBC Driver 18 for SQL Server}};SERVER={SERVER};DATABASE={DATABASE};"
            "Trusted_Connection=yes;TrustServerCertificate=yes")
REPORTS_SQL = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sql", "03_reports.sql")
PAGE_SIZE = 25
MODULES = [("people", "People and access"), ("property", "Property and location"), ("marketing", "Listing and marketing"),
           ("sales", "Sales"), ("leasing", "Leasing"), ("finance", "Finance"), ("maintenance", "Maintenance")]

app = Flask(__name__)
app.secret_key = os.urandom(32)          # new each run: sessions only need to live while the app runs


def connect():
    return pyodbc.connect(CONN_STR, autocommit=False)


class db:
    """Connection for a request. When the user picked a demo user under "Acting as", every statement
    runs as that database user (EXECUTE AS USER), so SQL Server applies that user's permissions.
    The name is checked against the list of demo users first, so it is safe to put in the statement."""

    def __enter__(self):
        self.cn = connect()
        self.user = acting_user()
        if self.user:
            self.cn.cursor().execute(f"EXECUTE AS USER = '{self.user}'")
        return self.cn

    def __exit__(self, *exc):
        try:
            if self.user:
                self.cn.rollback() if exc[0] else None
                self.cn.cursor().execute("REVERT")
        finally:
            self.cn.close()
        return False


def demo_users():
    global DEMO_USERS
    if DEMO_USERS is None:
        with connect() as cn:
            DEMO_USERS = {u: r for u, r in cn.cursor().execute("""
                SELECT u.name, STRING_AGG(r.name, ', ') FROM sys.database_principals u
                LEFT JOIN sys.database_role_members m ON m.member_principal_id = u.principal_id
                LEFT JOIN sys.database_principals r ON r.principal_id = m.role_principal_id
                WHERE u.type = 'S' AND u.name LIKE 'u[_]%' AND u.authentication_type = 0
                GROUP BY u.name ORDER BY u.name""").fetchall()}
    return DEMO_USERS


def acting_user():
    u = session.get("as_user")
    return u if u in demo_users() and re.fullmatch(r"u_\w+", u or "") else None


DEMO_USERS = None


def q(name):
    """Quote an identifier that came from the catalog."""
    return "[" + name.replace("]", "]]") + "]"


# ---------------------------------------------------------------- readable names
# The database keeps its names (INVOICE_LINE, ClientID, vw_OpenListings); the site shows readable ones.
WORDS = {"No": "number", "Sqm": "(m²)", "Pct": "%", "Id": "ID"}
ROLE_NAMES = {"manager": "Manager", "agent": "Agent", "accountant": "Accountant",
              "maintenance": "Maintenance coordinator", "viewer": "Viewer (read-only)"}
TYPE_NAMES = {"int": "whole number", "bigint": "whole number", "smallint": "whole number", "tinyint": "whole number",
              "decimal": "number", "numeric": "number", "money": "amount", "date": "date", "datetime2": "date and time",
              "datetime": "date and time", "time": "time", "bit": "yes / no", "varbinary": "binary", "char": "text",
              "varchar": "text", "nchar": "text", "nvarchar": "text"}


def nice(name):
    """INVOICE_LINE -> Invoice line, ClientID -> Client ID, vw_OpenListings -> Open listings, LineNo -> Line number."""
    if not name:
        return name
    name = re.sub(r"^(vw|u|re)_", "", name)
    if name.isupper() or "_" in name:
        parts = [p if p in ("ID", "IBAN") else p.lower() for p in name.split("_") if p]
    else:
        parts = re.findall(r"[A-Z]{2,}(?=[A-Z][a-z]|\b|\d)|[A-Z]?[a-z]+|[A-Z]+|\d+", name)
        parts = [WORDS.get(p, p if p.isupper() else p.lower()) for p in parts]
    text = " ".join(parts)
    return text[:1].upper() + text[1:]


def module_name(schema):
    return dict(MODULES).get(schema, nice(schema))


def role_name(role):
    return ROLE_NAMES.get(re.sub(r"^(re|u)_", "", role or ""), nice(role))


def type_name(t):
    return TYPE_NAMES.get(t, t)


def default_text(d):
    """('Unpaid') -> Unpaid, ((0)) -> 0, (sysdatetime()) -> now."""
    v = (d or "").strip("()").strip("'")
    return "now" if re.fullmatch(r"(sys|get)\w*date\w*", v, re.I) else v


# ---------------------------------------------------------------- catalog
class Table:
    def __init__(self, schema, name):
        self.schema, self.name = schema, name
        self.cols, self.pk, self.fks = [], [], {}          # fks: column -> (schema, table, column) for one-column FKs
        self.rows = 0
        self.is_view = False

    @property
    def label(self):
        return nice(self.name)

    @property
    def full(self):
        return f"{q(self.schema)}.{q(self.name)}"

    def col(self, name):
        return next(c for c in self.cols if c["name"] == name)


def load_catalog():
    tables = {}
    with connect() as cn:
        cur = cn.cursor()
        cur.execute("""
            SELECT s.name, t.name, c.name, ty.name, c.max_length, c.is_nullable, c.is_identity, c.is_computed,
                   dc.definition
                   , t.type
            FROM sys.objects t JOIN sys.schemas s ON s.schema_id = t.schema_id
            JOIN sys.columns c ON c.object_id = t.object_id
            JOIN sys.types ty ON ty.user_type_id = c.user_type_id
            LEFT JOIN sys.default_constraints dc ON dc.parent_object_id = c.object_id AND dc.parent_column_id = c.column_id
            WHERE t.type IN ('U', 'V') AND t.is_ms_shipped = 0
            ORDER BY s.name, t.name, c.column_id""")
        for s, t, c, ty, ml, nul, ident, comp, dflt, kind in cur.fetchall():
            tb = tables.setdefault((s, t), Table(s, t))
            tb.is_view = kind.strip() == "V"
            tb.cols.append(dict(name=c, type=ty, max_length=ml, nullable=bool(nul), identity=bool(ident),
                                computed=bool(comp), default=dflt, options=None))
        cur.execute("""
            SELECT s.name, t.name, c.name FROM sys.indexes i
            JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
            JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
            JOIN sys.tables t ON t.object_id = i.object_id JOIN sys.schemas s ON s.schema_id = t.schema_id
            WHERE i.is_primary_key = 1 ORDER BY s.name, t.name, ic.key_ordinal""")
        for s, t, c in cur.fetchall():
            tables[(s, t)].pk.append(c)
        cur.execute("""
            SELECT fk.object_id, ps.name, pt.name, pc.name, rs.name, rt.name, rc.name
            FROM sys.foreign_key_columns k JOIN sys.foreign_keys fk ON fk.object_id = k.constraint_object_id
            JOIN sys.tables pt ON pt.object_id = k.parent_object_id JOIN sys.schemas ps ON ps.schema_id = pt.schema_id
            JOIN sys.columns pc ON pc.object_id = k.parent_object_id AND pc.column_id = k.parent_column_id
            JOIN sys.tables rt ON rt.object_id = k.referenced_object_id JOIN sys.schemas rs ON rs.schema_id = rt.schema_id
            JOIN sys.columns rc ON rc.object_id = k.referenced_object_id AND rc.column_id = k.referenced_column_id""")
        by_fk = {}
        for oid, ps, pt, pc, rs, rt, rc in cur.fetchall():
            by_fk.setdefault(oid, []).append((ps, pt, pc, rs, rt, rc))
        for parts in by_fk.values():
            if len(parts) == 1:                              # composite FKs stay plain inputs
                ps, pt, pc, rs, rt, rc = parts[0]
                tables[(ps, pt)].fks[pc] = (rs, rt, rc)
        cur.execute("""
            SELECT s.name, t.name, cc.definition FROM sys.check_constraints cc
            JOIN sys.tables t ON t.object_id = cc.parent_object_id JOIN sys.schemas s ON s.schema_id = t.schema_id""")
        for s, t, d in cur.fetchall():                       # Status IN (...) is stored as ([Status]='A' OR [Status]='B')
            names = set(re.findall(r"\[(\w+)\]", d))
            vals = re.findall(r"\[\w+\]='([^']*)'", d)
            if len(names) == 1 and vals and re.fullmatch(r"\(*(\[\w+\]='[^']*'\s*(OR\s*)?)+\)*", d.strip()):
                col = names.pop()
                try:
                    tables[(s, t)].col(col)["options"] = vals
                except StopIteration:
                    pass
        cur.execute("""SELECT s.name, t.name, SUM(p.rows) FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
                       JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1) GROUP BY s.name, t.name""")
        for s, t, n in cur.fetchall():
            tables[(s, t)].rows = n
    return tables


CATALOG = None


def catalog():
    global CATALOG
    if CATALOG is None:
        CATALOG = load_catalog()
    return CATALOG


def get_table(schema, table):
    t = catalog().get((schema, table))
    if t is None:
        abort(404)
    return t


def label_column(t):
    names = [c["name"] for c in t.cols]
    if "FirstName" in names and "LastName" in names:
        return "CONCAT([FirstName], ' ', [LastName])"
    for c in t.cols:
        if c["type"] in ("nvarchar", "varchar") and re.search(r"Name|Title", c["name"]):
            return q(c["name"])
    return None


def fk_options(t, col):
    """Dropdown choices for a one-column FK: (value, label). None when the parent table is too big for a list."""
    rs, rt, rc = t.fks[col]
    parent = get_table(rs, rt)
    if parent.rows > 1000:
        return None
    lab = label_column(parent)
    sql = f"SELECT {q(rc)} AS k, {lab or q(rc)} AS l FROM {parent.full} ORDER BY k"
    try:
        with db() as cn:
            return [(str(v), f"{v} - {l}" if lab else str(v)) for v, l in cn.cursor().execute(sql).fetchall()]
    except pyodbc.Error:
        return None                                         # this user may not read the parent table: plain input


# ---------------------------------------------------------------- values
def to_text(v):
    if v is None:
        return ""
    if isinstance(v, datetime):
        return v.isoformat(timespec="minutes")
    if isinstance(v, (date, time)):
        return v.isoformat()
    if isinstance(v, bytes):
        return "0x" + v.hex().upper()[:16] + "…"
    if isinstance(v, bool):
        return "1" if v else "0"
    if isinstance(v, Decimal):
        return format(v, "f")
    return str(v)


def input_kind(c):
    ty = c["type"]
    if c["name"] == "PasswordHash":
        return "password"
    if ty in ("int", "bigint", "smallint", "tinyint"):
        return "int"
    if ty in ("decimal", "numeric", "money", "float", "real"):
        return "decimal"
    if ty == "date":
        return "date"
    if ty in ("datetime2", "datetime", "smalldatetime"):
        return "datetime"
    if ty == "time":
        return "time"
    if ty == "bit":
        return "bit"
    if ty in ("nvarchar", "varchar") and (c["max_length"] == -1 or c["max_length"] > 400):
        return "textarea"
    return "text"


def hash_password(pw):
    """PBKDF2-HMAC-SHA256, 100,000 rounds: 16-byte salt followed by the 32-byte key (same format as the sample data)."""
    salt = os.urandom(16)
    return salt + hashlib.pbkdf2_hmac("sha256", pw.encode("utf-8"), salt, 100_000)


def editable(t, for_insert):
    """Columns the user may type: no identity or computed columns; on update, no key columns."""
    return [c for c in t.cols if not c["identity"] and not c["computed"]
            and (for_insert or c["name"] not in t.pk)]


def collect(t, cols, for_insert):
    """Form -> (column names, parameter values). Empty means NULL, or DEFAULT on insert when the column has one."""
    names, params = [], []
    for c in cols:
        if not for_insert and c["name"] not in request.form:
            continue                                        # update: a column the form did not send stays as it is
        raw = request.form.get(c["name"], "")
        if c["name"] == "PasswordHash":
            if not raw:
                if for_insert:
                    raise ValueError("A password is required.")
                continue                                    # update: keep the old hash
            names.append(c["name"]); params.append(hash_password(raw))
            continue
        raw = raw.strip()
        if raw == "":
            if for_insert and c["default"] is not None:
                continue                                    # let the DEFAULT constraint fill it
            names.append(c["name"]); params.append(None)
            continue
        if input_kind(c) == "datetime" and len(raw) == 16:
            raw += ":00"
        names.append(c["name"]); params.append(raw)
    return names, params


def key_from_request(t):
    try:
        return [request.args[f"pk_{c}"] for c in t.pk]
    except KeyError:
        abort(400)


def key_args(t, row):
    return {f"pk_{c}": to_text(row[c]) for c in t.pk}


# ---------------------------------------------------------------- errors
FRIENDLY = {
    547: "Blocked by a constraint (a foreign key or CHECK rule).",
    229: "Permission denied: the current database user may not do this (user control).",
    230: "Permission denied on a column: the current database user may not use it (user control).",
    550: "Refused by WITH CHECK OPTION: the row would no longer belong to the view.",
    2627: "Blocked: a row with this key or unique value already exists.",
    2601: "Blocked by a unique index: this value is already used.",
    515: "A required (NOT NULL) column was left empty.",
    245: "A value has the wrong type for its column.",
    8114: "A value has the wrong type for its column.",
    241: "A date or time value is not valid.",
    242: "A date or time value is out of range.",
    8152: "A text value is longer than the column allows.",
    2628: "A text value is longer than the column allows.",
    8115: "A number is too large for its column.",
}


def explain(err):
    msg = str(err.args[1] if len(err.args) > 1 else err)
    # Each message ends ". (number)"; the first is the real error, later ones only say "terminated".
    # A key value in the text, like "(29901010199999).", is not an error number.
    codes = re.findall(r"\.\s?\((\d+)\)", msg)
    code = int(codes[0]) if codes else None
    clean = re.sub(r"\[Microsoft\]\[ODBC Driver \d+ for SQL Server\]\[SQL Server\]", "", msg)
    clean = re.sub(r"(\.)\s?\(\d+\)\s*(\(SQLExecDirectW\))?", r"\1", clean).strip()
    detail = ""
    c = re.search(r'conflicted with the (\w+) constraint "([^"]+)".*?table "([^"]+)"(?:, column \'([^\']+)\')?', clean)
    if c:
        kind, name, tbl, col = c.groups()
        what = {"REFERENCE": "foreign key", "FOREIGN": "foreign key", "CHECK": "CHECK"}.get(kind, kind)
        tname = nice(tbl.split(".")[-1])
        if kind in ("REFERENCE", "FOREIGN") and "DELETE" in clean:
            detail = f"Other rows in {tname} still point to this row, so it cannot be deleted. Delete or change those first."
        elif kind in ("REFERENCE", "FOREIGN"):
            detail = f"The value chosen for {nice(col) if col else 'a linked field'} does not exist in {tname}."
        elif kind == "CHECK":
            detail = f"The value of {nice(col) if col else 'a field'} in {tname} is not one of the allowed values."
        else:
            detail = f"Rule broken in {tname}{' on ' + nice(col) if col else ''}."
    return FRIENDLY.get(code, "SQL Server refused the statement."), detail, clean, code


def run_dml(sql, params):
    with db() as cn:
        cur = cn.cursor()
        cur.execute(sql, params)
        n = cur.rowcount
        out = cur.fetchone() if sql.lstrip().upper().startswith("INSERT") and "OUTPUT" in sql else None
        cn.commit()
    return n, out


def show_sql(sql, params):
    shown = [("<binary hash>" if isinstance(p, bytes) else p) for p in params]
    session["last_sql"] = {"sql": sql, "params": [str(p) if p is not None else "NULL" for p in shown]}


# ---------------------------------------------------------------- CSRF
@app.before_request
def csrf():
    if "csrf" not in session:
        session["csrf"] = os.urandom(16).hex()
    if request.method == "POST" and not hmac.compare_digest(request.form.get("_csrf", ""), session["csrf"]):
        abort(400, "Missing or wrong form token.")


@app.context_processor
def globals_():
    return dict(csrf_token=session.get("csrf", ""), modules=MODULES, to_text=to_text, input_kind=input_kind,
                nice=nice, module_name=module_name, role_name=role_name, type_name=type_name, default_text=default_text,
                acting=acting_user(), demo_users=demo_users())


# ---------------------------------------------------------------- pages
@app.route("/")
def home():
    tables = [t for t in catalog().values() if not t.is_view]
    groups = [(s, title, sorted((t for t in tables if t.schema == s), key=lambda t: t.name)) for s, title in MODULES]
    views = sorted((t for t in catalog().values() if t.is_view), key=lambda t: (t.schema, t.name))
    total = sum(t.rows for t in tables)
    return render_template("home.html", groups=groups, views=views, ntables=len(tables), total=total, server=SERVER, db=DATABASE)


@app.route("/refresh")
def refresh():
    global CATALOG, DEMO_USERS
    CATALOG = DEMO_USERS = None
    return redirect(request.referrer or url_for("home"))


@app.route("/t/<schema>/<table>")
def browse(schema, table):
    t = get_table(schema, table)
    search = request.args.get("q", "").strip()
    page = max(1, request.args.get("page", 1, type=int))
    where, params = "", []
    text_cols = [c["name"] for c in t.cols if c["type"] in ("nvarchar", "varchar", "nchar", "char")]
    if search:
        conds = [f"{q(c)} LIKE ?" for c in text_cols]
        if search.isdigit():
            conds += [f"{q(c)} = ?" for c in t.pk]
        where = " WHERE " + " OR ".join(conds) if conds else " WHERE 1 = 0"
        params = [f"%{search}%"] * len(text_cols) + ([int(search)] * len(t.pk) if search.isdigit() else [])
    order = ", ".join(q(c) for c in t.pk) or "(SELECT NULL)"
    sql = f"SELECT * FROM {t.full}{where} ORDER BY {order} OFFSET ? ROWS FETCH NEXT ? ROWS ONLY"
    with db() as cn:
        cur = cn.cursor()
        total = cur.execute(f"SELECT COUNT(*) FROM {t.full}{where}", params).fetchone()[0]
        rows = cur.execute(sql, params + [(page - 1) * PAGE_SIZE, PAGE_SIZE]).fetchall()
        names = [d[0] for d in cur.description]
    rows = [dict(zip(names, r)) for r in rows]
    return render_template("browse.html", t=t, rows=rows, names=names, total=total, page=page,
                           pages=max(1, math.ceil(total / PAGE_SIZE)), search=search, key_args=key_args,
                           select_sql=sql.replace("OFFSET ? ROWS FETCH NEXT ? ROWS ONLY", f"OFFSET {(page - 1) * PAGE_SIZE} ROWS FETCH NEXT {PAGE_SIZE} ROWS ONLY"),
                           last=session.pop("last_sql", None))


def form_fields(t, cols, values):
    fields = []
    for c in cols:
        opts = fk_options(t, c["name"]) if c["name"] in t.fks else None
        fields.append(dict(c=c, kind=input_kind(c), value=values.get(c["name"], ""), fk=t.fks.get(c["name"]),
                           fk_options=opts))
    return fields


@app.route("/t/<schema>/<table>/new", methods=["GET", "POST"])
def insert(schema, table):
    t = get_table(schema, table)
    if t.is_view:
        abort(400)
    cols = editable(t, True)
    if request.method == "POST":
        try:
            names, params = collect(t, cols, True)
            out = ", ".join(f"INSERTED.{q(c)}" for c in t.pk)
            sql = (f"INSERT INTO {t.full} ({', '.join(q(n) for n in names)}) OUTPUT {out} VALUES ({', '.join('?' * len(names))})"
                   if names else f"INSERT INTO {t.full} OUTPUT {out} DEFAULT VALUES")
            show_sql(sql, params)
            _, key = run_dml(sql, params)
            t.rows += 1
            flash(("ok", f"Added 1 row to {t.label} (key {', '.join(to_text(k) for k in key)})."))
            return redirect(url_for("browse", schema=schema, table=table, q=to_text(key[0]) if len(t.pk) == 1 else ""))
        except ValueError as e:
            flash(("error", str(e), "", ""))
        except pyodbc.Error as e:
            session.pop("last_sql", None)
            flash(("error",) + explain(e)[:3])
        values = {c["name"]: request.form.get(c["name"], "") for c in cols if c["name"] != "PasswordHash"}
    else:
        values = {}
    return render_template("form.html", t=t, fields=form_fields(t, cols, values), mode="insert",
                           defaults={c["name"]: c["default"] for c in cols if c["default"]})


def fetch_row(t, key):
    where = " AND ".join(f"{q(c)} = ?" for c in t.pk)
    with db() as cn:
        cur = cn.cursor()
        r = cur.execute(f"SELECT * FROM {t.full} WHERE {where}", key).fetchone()
        if r is None:
            abort(404)
        return dict(zip([d[0] for d in cur.description], r))


@app.route("/t/<schema>/<table>/edit", methods=["GET", "POST"])
def update(schema, table):
    t = get_table(schema, table)
    if not t.pk:
        abort(400)
    key = key_from_request(t)
    row = fetch_row(t, key)
    cols = editable(t, False)
    if not cols:
        flash(("error", "Every column of this table is part of its key, so there is nothing to update. Delete the row and insert a new one.", "", ""))
        return redirect(url_for("browse", schema=schema, table=table))
    if request.method == "POST":
        try:
            names, params = collect(t, cols, False)
            sql = (f"UPDATE {t.full} SET {', '.join(f'{q(n)} = ?' for n in names)} "
                   f"WHERE {' AND '.join(f'{q(c)} = ?' for c in t.pk)}")
            show_sql(sql, params + key)
            n, _ = run_dml(sql, params + key)
            flash(("ok", f"Saved the changes to {t.label}."))
            return redirect(url_for("browse", schema=schema, table=table, q=key[0] if len(t.pk) == 1 else ""))
        except ValueError as e:
            flash(("error", str(e), "", ""))
        except pyodbc.Error as e:
            session.pop("last_sql", None)
            flash(("error",) + explain(e)[:3])
        values = {c["name"]: request.form.get(c["name"], "") for c in cols if c["name"] != "PasswordHash"}
    else:
        values = {c["name"]: to_text(row[c["name"]]) for c in cols if c["name"] != "PasswordHash"}
    return render_template("form.html", t=t, fields=form_fields(t, cols, values), mode="update",
                           keyvals=list(zip(t.pk, key)), defaults={})


@app.route("/t/<schema>/<table>/delete", methods=["GET", "POST"])
def delete(schema, table):
    t = get_table(schema, table)
    key = key_from_request(t)
    row = fetch_row(t, key)
    sql = f"DELETE FROM {t.full} WHERE {' AND '.join(f'{q(c)} = ?' for c in t.pk)}"
    if request.method == "POST":
        try:
            show_sql(sql, key)
            n, _ = run_dml(sql, key)
            t.rows -= n
            flash(("ok", f"Deleted 1 row from {t.label}. Rows that belong to it (ON DELETE CASCADE) were deleted too."))
        except pyodbc.Error as e:
            session.pop("last_sql", None)
            flash(("error",) + explain(e)[:3])
        return redirect(url_for("browse", schema=schema, table=table))
    return render_template("delete.html", t=t, row=row, sql=sql, key=list(zip(t.pk, key)))


# ---------------------------------------------------------------- reports (R#4 queries, read-only)
def load_reports():
    text = open(REPORTS_SQL, encoding="utf-8").read()
    found = re.findall(r"-- Q(\d+)\. (.+?)\n-- (.+?)\n(.*?)\nGO", text, re.S)
    return [dict(n=int(n), title=t, question=qn, sql=s.strip()) for n, t, qn, s in found]


@app.route("/reports")
@app.route("/reports/<int:n>")
def reports(n=None):
    reps = load_reports()
    current, names, rows, error = None, [], [], None
    if n is not None:
        current = next((r for r in reps if r["n"] == n), None)
        if current is None:
            abort(404)
        try:
            with db() as cn:
                cur = cn.cursor()
                cur.execute(current["sql"])
                names = [d[0] for d in cur.description]
                rows = cur.fetchall()
        except pyodbc.Error as e:
            error = explain(e)[2]
    return render_template("reports.html", reps=reps, current=current, names=names, rows=rows, error=error)


@app.errorhandler(pyodbc.Error)
def db_error(e):
    friendly, detail, raw, code = explain(e)
    if code in (229, 230):
        return render_template("denied.html", friendly=friendly, raw=raw), 403
    return render_template("error.html", msg=raw, server=SERVER, db=DATABASE), 500


# ---------------------------------------------------------------- user control
@app.route("/act-as", methods=["POST"])
def act_as():
    u = request.form.get("user", "")
    session["as_user"] = u if u in demo_users() else None
    flash(("ok", f"Now acting as {role_name(u)}. Every statement runs with this user's permissions." if session["as_user"]
           else "Now acting as the administrator (full rights)."))
    return redirect(request.referrer or url_for("home"))


@app.route("/security")
def security():
    with connect() as cn:
        cur = cn.cursor()
        synonyms = cur.execute("""SELECT SCHEMA_NAME(schema_id) + '.' + name, base_object_name FROM sys.synonyms ORDER BY name""").fetchall()
        perms = cur.execute("""
            SELECT pr.name, p.state_desc, p.permission_name,
                   CASE p.class WHEN 3 THEN 'SCHEMA ' + SCHEMA_NAME(p.major_id)
                        ELSE OBJECT_SCHEMA_NAME(p.major_id) + '.' + OBJECT_NAME(p.major_id)
                             + ISNULL(' (' + COL_NAME(p.major_id, NULLIF(p.minor_id, 0)) + ')', '') END
            FROM sys.database_permissions p JOIN sys.database_principals pr ON pr.principal_id = p.grantee_principal_id
            WHERE pr.name LIKE 're[_]%' AND p.permission_name <> 'CONNECT'
            ORDER BY pr.name, 4, p.permission_name""").fetchall()
    roles = {}
    for role, state, perm, on in perms:
        if on.startswith("SCHEMA "):
            on = "all short names (synonyms)" if on[7:] == "dbo" else "all of " + module_name(on[7:])
        else:
            m = re.fullmatch(r"(\w+)\.(\w+)(?: \((\w+)\))?", on)
            if m:
                on = (m[2] + " (short name)" if m[1] == "dbo" else nice(m[2])) + (" (view)" if m[2].startswith("vw_") else "") + (f", column {nice(m[3])}" if m[3] else "")
        roles.setdefault(role, []).append((state.replace("_WITH_GRANT_OPTION", " WITH GRANT OPTION"), perm, on))
    views = sorted((t for t in catalog().values() if t.is_view), key=lambda t: (t.schema, t.name))
    members = {}
    for u, r in demo_users().items():
        members.setdefault(r, []).append(u)
    synonyms = [(n.split(".")[-1], nice(b.replace("[", "").replace("]", "").split(".")[-1])) for n, b in synonyms]
    return render_template("security.html", synonyms=synonyms, roles=roles, views=views, members=members)


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=5000, debug=False)
