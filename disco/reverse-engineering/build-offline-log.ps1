$source='C:\Disco\6000\cver\360\bin\LogDBDlg_dao_test.exe'
$target='C:\Disco\6000\cver\360\bin\LogDBDlg_offline.exe'
if(Test-Path $target){throw 'Output exists'}
$b=[IO.File]::ReadAllBytes($source);$pe=[BitConverter]::ToInt32($b,60);$n=[BitConverter]::ToUInt16($b,$pe+6);$opt=$pe+24;$sz=[BitConverter]::ToUInt16($b,$pe+20);$table=$opt+$sz
$sections=for($i=0;$i -lt $n;$i++){$p=$table+40*$i;[pscustomobject]@{RVA=[BitConverter]::ToUInt32($b,$p+12);VS=[BitConverter]::ToUInt32($b,$p+8);Raw=[BitConverter]::ToUInt32($b,$p+20);RS=[BitConverter]::ToUInt32($b,$p+16)}}
function Offset([uint32]$rva){foreach($s in $sections){if($rva -ge $s.RVA -and $rva -lt $s.RVA+$s.RS){return [int]($s.Raw+$rva-$s.RVA)}};throw 'Unmapped RVA'}
function Align([int]$v,[int]$a){return [int]([Math]::Ceiling($v/[double]$a)*$a)}
$newRVA=Align (($sections | ForEach-Object {$_.RVA+[Math]::Max($_.VS,$_.RS)} | Measure-Object -Maximum).Maximum) 4096
$newRaw=Align $b.Length 512
if($table+40*($n+1) -gt ($sections.Raw | Measure-Object -Minimum).Minimum){throw 'No section-header room'}
$dir='C:\Disco\6000\cver\360\offline-log'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
$payload=[Collections.Generic.List[byte]]::new();$addresses=@()
foreach($name in 'LOG002.accdb','LOG_COMP.accdb','LOGDUMMY.accdb','LOGTEMP.accdb'){$addresses+=([uint32](0x400000+$newRVA+$payload.Count));$payload.AddRange([Text.Encoding]::ASCII.GetBytes((Join-Path $dir $name)+[char]0))}
$rawSize=Align $payload.Count 512
$out=New-Object byte[] ($newRaw+$rawSize);[Array]::Copy($b,$out,$b.Length);[Array]::Copy($payload.ToArray(),0,$out,$newRaw,$payload.Count)
function Write32([int]$p,[uint32]$v){[Array]::Copy([BitConverter]::GetBytes($v),0,$out,$p,4)}
$branch=Offset 0x1B44
if([BitConverter]::ToString($b,$branch,2) -ne '0F-84'){throw 'Unexpected directory branch'}
$out[$branch]=0xE9;Write32 ($branch+1) (0x1CBC-(0x1B44+5));$out[$branch+5]=0x90
$rvas=0x1CBC,0x1CCD,0x1CDE,0x1CEF
for($i=0;$i -lt 4;$i++){$p=Offset $rvas[$i];if($b[$p] -ne 0x68){throw 'Expected fallback filename push'};Write32 ($p+1) $addresses[$i]}
$header=$table+40*$n
[Array]::Copy([Text.Encoding]::ASCII.GetBytes('.offcfg'),0,$out,$header,7)
Write32 ($header+8) $payload.Count;Write32 ($header+12) $newRVA;Write32 ($header+16) $rawSize;Write32 ($header+20) $newRaw;Write32 ($header+36) 0x40000040
[Array]::Copy([BitConverter]::GetBytes([uint16]($n+1)),0,$out,$pe+6,2)
Write32 ($opt+56) (Align ($newRVA+$payload.Count) 4096)
Write32 ($opt+8) ([BitConverter]::ToUInt32($b,$opt+8)+$rawSize)
[IO.File]::WriteAllBytes($target,$out)
Get-FileHash $target | Select-Object Path,Hash
