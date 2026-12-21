// GrugletDB (experimental, alpha: synthetic data only). The framework ships it as a
// Composer dependency; its ADOdb driver must be registered before the DSN is opened.
require_once __DIR__ . '/../../../vendor/adodb/adodb-php/adodb.inc.php';
require_once __DIR__ . '/../../../vendor/linkingtechnologies/grugletdb/drivers/adodb/register.php';
$dbpath = str_replace('+', '%20', urlencode(CAMILA_VAR_ROOTDIR . '/db/grugletdb'));
$dsn = 'grugletdb://' . $dbpath;
unset($dbpath);
// PDO cannot open GrugletDB: the CRUD API has to go through ADOdb.
define('CAMILA_API_DB_ADODB', true);
