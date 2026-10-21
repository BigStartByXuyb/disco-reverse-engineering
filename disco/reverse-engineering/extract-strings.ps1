param([string]$InputFile='C:\Disco\6000\cver\360\bin\Starter3.exe',[string]$OutputFile='C:\Disco\reverse-engineering\Starter3.strings.csv')
$raw=[IO.File]::ReadAllBytes($InputFile)
$pe=[BitConverter]::ToInt32($raw,0x3c)
$count=[BitConverter]::ToUInt16($raw,$pe+6)
$optSize=[BitConverter]::ToUInt16($raw,$pe+20)
$base=[BitConverter]::ToUInt32($raw,$pe+24+28)
$sections=for($i=0;$i -lt $count;$i++) {
 $p=$pe+24+$optSize+40*$i
 [pscustomobject]@{RVA=[BitConverter]::ToUInt32($raw,$p+12);Size=[BitConverter]::ToUInt32($raw,$p+16);Raw=[BitConverter]::ToUInt32($raw,$p+20)}
}
function Address([int]$offset) {
 foreach($s in $sections) { if($offset -ge $s.Raw -and $offset -lt ($s.Raw+$s.Size)) { return ('{0:X8}' -f ($base+$s.RVA+$offset-$s.Raw)) } }
 return ''
}
$rows = & {
 $ascii=[Text.Encoding]::GetEncoding(28591).GetString($raw)
 foreach($m in [regex]::Matches($ascii,'[\x20-\x7e]{4,}')) { [pscustomobject]@{Address=(Address $m.Index);Offset=$m.Index;Encoding='ASCII';Text=$m.Value} }
 foreach($alignment in 0,1) {
  $wide=[Text.Encoding]::Unicode.GetString($raw,$alignment,$raw.Length-$alignment)
  foreach($m in [regex]::Matches($wide,'[\x20-\x7e]{4,}')) {
   $offset=$alignment+2*$m.Index
   [pscustomobject]@{Address=(Address $offset);Offset=$offset;Encoding='UTF16LE';Text=$m.Value}
  }
 }
}
$rows | Export-Csv -LiteralPath $OutputFile -NoTypeInformation -Encoding utf8
$rows | Where-Object Text -match '^(LOAD|RUN|WAITEVENT|SCMP|NCMP|MSG|EXISTS|WAIT)$|offline|off.line|simulat|simulator|\.msr|/demo|/sim|/offline' | Format-Table -AutoSize
