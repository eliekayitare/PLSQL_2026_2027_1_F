"""
Database import shim for python-oracledb on this Windows machine.

python-oracledb imports native extensions (``thick_impl``, ``arrow_impl`` and
``thin_impl``) even when the application only uses thin mode.  Windows
Application Control blocks one or more of those DLLs on this laptop.

The project never uses thick mode or Arrow fetching, so we first try a small
``thick_impl`` stub.  If the package still cannot import, we fall back to the
SQL*Plus adapter in ``sqlplus_db.py`` so the read-only reports and AI assistant
keep working.  The bulk ETL loader still needs a working python-oracledb.
"""

import sys
import types

if "oracledb.thick_impl" not in sys.modules:
    _thick_stub = types.ModuleType("oracledb.thick_impl")

    def _init_thick_impl(package):
        # Deliberately empty: this project uses thin mode only.
        return None

    _thick_stub.init_thick_impl = _init_thick_impl
    sys.modules["oracledb.thick_impl"] = _thick_stub

try:
    import oracledb  # noqa: E402  (must come after the shim)
    DB_BACKEND = "oracledb"
except Exception as _import_error:  # Application Control can block native DLLs
    from sqlplus_db import oracledb  # noqa: E402
    DB_BACKEND = "sqlplus"
    DB_IMPORT_ERROR = _import_error

__all__ = ["oracledb", "DB_BACKEND"]
