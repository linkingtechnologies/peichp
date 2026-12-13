// Heroku-compatible PostgreSQL URL provided at runtime.
$url = getenv('DATABASE_URL');
if ($url === false || $url === '') {
    throw new RuntimeException('DATABASE_URL is required for the PostgreSQL profile');
}
$parts = parse_url($url);
if ($parts === false || !in_array($parts['scheme'] ?? '', ['postgres', 'postgresql', 'postgres9'], true)
    || empty($parts['host']) || empty($parts['path']) || !isset($parts['user'], $parts['pass'])) {
    throw new RuntimeException('Invalid PostgreSQL DATABASE_URL');
}
// Preserve percent-encoded credentials, optional port and connection options.
$dsn = 'postgres9://' . substr($url, strpos($url, '://') + 3);
unset($url, $parts);
