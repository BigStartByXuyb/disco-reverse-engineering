$root='C:\Disco\6000\cver\360'
$pattern='(?i)offline|off[-_ ]line|simulat|simulator|sim[_ -]?mode|mode[_ -]?sim|standalone|dummy|virtual[_ -]?(axis|machine|device)|demo[_ -]?mode|no[_ -]?hardware|hardware[_ -]?less|localhost|127\.0\.0\.1|\.msr|KTypeSim'
$files=@(Get-ChildItem "$root\bin" -File | Where-Object Extension -in '.exe','.dll')+@(Get-ChildItem "$root\dsbin" -Filter '*.DMB' -File)
$hits=foreach($file in $files) {
 $raw=[IO.File]::ReadAllBytes($file.FullName)
 $ascii=[Text.Encoding]::GetEncoding(28591).GetString($raw)
 foreach($m in [regex]::Matches($ascii,'[\x20-\x7e]{4,}')) {
  if($m.Value -match $pattern) { [pscustomobject]@{Module=$file.Name;Offset=$m.Index;Encoding='ASCII';Text=$m.Value} }
 }
 foreach($alignment in 0,1) {
  $wide=[Text.Encoding]::Unicode.GetString($raw,$alignment,$raw.Length-$alignment)
  foreach($m in [regex]::Matches($wide,'[\x20-\x7e]{4,}')) {
   if($m.Value -match $pattern) { [pscustomobject]@{Module=$file.Name;Offset=($alignment+2*$m.Index);Encoding='UTF16LE';Text=$m.Value} }
  }
 }
}
$hits | Export-Csv 'C:\Disco\reverse-engineering\offline-module-hits.csv' -NoTypeInformation -Encoding utf8
$hits | Where-Object Text -notmatch 'standalone=|SmartDockingStandalone|KTypeSim\.pdb|KTypeSim\.dll|CKTypeSimApp' | Format-Table -Wrap
