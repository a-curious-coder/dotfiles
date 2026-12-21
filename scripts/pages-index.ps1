# Rebuild the page store's index.html: every page, newest first. page-drop runs it after each drop.
$ErrorActionPreference = 'Stop'
$root = 'C:\Users\callu\pages'
$items = Get-ChildItem $root -Recurse -Filter *.html |
  Where-Object { $_.DirectoryName -ne $root } |
  Sort-Object LastWriteTime -Descending |
  ForEach-Object {
    $rel = $_.FullName.Substring($root.Length + 1) -replace '\\', '/'
    $m = [regex]::Match((Get-Content $_.FullName -Raw), '<title>(.*?)</title>', 'Singleline')
    $title = if ($m.Success) { $m.Groups[1].Value.Trim() } else { [Net.WebUtility]::HtmlEncode($_.BaseName) } # a <title> is HTML text already
    $where = [Net.WebUtility]::HtmlEncode(((Split-Path $rel -Parent) -replace '\\', '/'))
    "<li><a href=""$([uri]::EscapeUriString($rel))"">$title</a><br><small>$where &middot; $($_.LastWriteTime.ToString('d MMM HH:mm'))</small></li>"
  }
$html = @"
<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>pages</title><style>
body{font:17px/1.5 -apple-system,system-ui,sans-serif;max-width:640px;margin:1.5rem auto;padding:0 1rem;color:#1d1d1f;background:#fbfbfa}
ul{list-style:none;padding:0}li{padding:.6rem 0;border-bottom:1px solid #ddd}a{color:inherit;font-weight:600}small{color:#777}
@media(prefers-color-scheme:dark){body{background:#161616;color:#e6e6e6}li{border-color:#333}}
</style></head><body><h1>pages</h1><ul>
$($items -join "`n")
</ul></body></html>
"@
[IO.File]::WriteAllText("$root\index.html", $html, (New-Object Text.UTF8Encoding $false))
