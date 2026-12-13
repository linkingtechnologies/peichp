// SQLite: resolve the database path at runtime for portable packages.
$dbpath = str_replace('+', '%20', urlencode(CAMILA_VAR_ROOTDIR . '/db/camila.db'));
$dsn = 'sqlite3://' . $dbpath;
unset($dbpath);
