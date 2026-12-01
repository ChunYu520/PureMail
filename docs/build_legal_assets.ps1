$ErrorActionPreference = 'Stop'
$assets = Join-Path $PSScriptRoot '../entry/src/main/resources/rawfile'
$documents = @{
    'PRIVACY_POLICY.md' = 'privacy-policy.html'
    'TERMS_OF_USE.md' = 'terms-of-use.html'
}

foreach ($document in $documents.Keys) {
    $markdown = Join-Path $PSScriptRoot $document
    $body = (ConvertFrom-Markdown -LiteralPath $markdown).Html
    $html = @"
<!doctype html>
<!-- Generated from docs/$document. Use docs/build_legal_assets.ps1 to update. -->
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<style>
  :root { color-scheme: light dark; }
  body {
    margin: 0;
    padding: 4px 16px 20px;
    background: #fff;
    color: #19212f;
    font: 15px/1.75 system-ui, sans-serif;
    overflow-wrap: anywhere;
  }
  h1 { display: none; }
  h2 { font-size: 16px; margin-top: 1.6em; }
  ul { padding-inline-start: 1.4em; }
  li + li { margin-top: .5em; }
  table { width: 100%; border-collapse: collapse; font-size: 14px; }
  th, td { border: 1px solid #d5dce5; text-align: left; vertical-align: top; padding: 7px; }
  a { color: #2455bf; }
  @media (max-width: 420px) {
    table, tbody, tr, td { display: block; width: auto; }
    thead { display: none; }
    tr { padding: 8px; margin: 8px 0; border: 1px solid #d5dce5; border-radius: 8px; }
    td { padding: 2px 4px; border: 0; }
    td:first-child { font-weight: 650; }
  }
  @media (prefers-color-scheme: dark) {
    body { background: #202126; color: #eef1f8; }
    th, td, tr { border-color: #505767; }
    a { color: #a9c5ff; }
  }
</style>
</head>
<body>
$body
</body>
</html>
"@
    Set-Content -LiteralPath (Join-Path $assets $documents[$document]) -Value $html -Encoding utf8
}
