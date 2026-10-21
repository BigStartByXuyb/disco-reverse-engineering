$ErrorActionPreference='Stop'
$dir='C:\Disco\6000\cver\360\sdf'
$enc=[Text.Encoding]::GetEncoding(28591)
$script:generated=[Collections.Generic.List[string]]::new()
function ReadSdf($name){$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir $name)))}
function WriteSdf($name,$text){[IO.File]::WriteAllBytes((Join-Path $dir $name),$enc.GetBytes($text));if(-not $script:generated.Contains($name)){$script:generated.Add($name)}}
function View($source,$target,$back,$label,$unit='UNIT_MODE'){
 $s=ReadSdf $source
 $from=$s.IndexOf('@FIELD');$to=$s.IndexOf('@FKEY')
 if($from -lt 0 -or $to -lt $from){throw "Missing field block: $source"}
 $fields=$s.Substring($from,$to-$from)
 $fields=[regex]::Replace($fields,'(?m)^\^B16,.*\r?\n','')
 $fields=$fields.Replace('@FIELD.COMMON',"@FIELD.COMMON`r`n"+'^LOF,,5,0,1260,40,"OFFLINE '+$label+' - VIEW ONLY",FONT4,1,$TITLE_C,5,$TITLE_BACK_C')
 if($target -eq 'EGIO.SDF'){
  $fields="@FIELD`r`n"+'^L00,,5,0,1260,40,"OFFLINE I/O - VIEW ONLY",FONT4,1,$TITLE_C,5,$TITLE_BACK_C'+"`r`n"+'^L01,,110,100,1000,60,"Live DI / DO status requires the machine I/O service.",FONT3'+"`r`n"+'^L02,,110,180,1000,60,"No live I/O data is available in this offline session.",FONT3'+"`r`n"+'^L03,,110,260,1000,60,"Output switching is unavailable. Use EXIT to return.",FONT3'+"`r`n@FIELD.COMMON`r`n"
 }
 if($target -eq 'EG72.SDF'){$fields+="`r`n"+'^LNOTE,,650,280,440,90,"OFFLINE: no live axis or I/O data. Outputs disabled.",FONT2'+"`r`n"}
 $head="@INIT`r`nSCRNTYPE=WORK`r`nSTATUS=BASIC.SDS`r`nMENUKEY=NOBUTTON.SDM`r`n%%6 SetMinPanel`r`nSSET UNIT `$$unit`r`n@MAIN`r`nDISABLE *01,*02,*03,*04,*05,*06,*07,*08,*09,*10,*55,*56,*80,*81,*96,ENT`r`nENABLE *54`r`n"
 $tail="`r`n"+'^B16,,1118,596,134,70,"",FONT7,1216'+"`r`n@FKEY`r`n^*54,MENU $back`r`n^B16,=^*54`r`n@END`r`n"
 WriteSdf $target ($head+$fields+$tail)
}
View 'MENU71.SDF' 'EG71.SDF' 'EGLIST.SDF' 'FLANGE DRESS' 'UNIT_FDRS'
View 'MENU71_CT.SDF' 'EG71CT.SDF' 'EGLIST.SDF' 'FLANGE DRESS CT' 'UNIT_FDRS'
View 'MENU72.SDF' 'EG72.SDF' 'ENGOF.SDF' 'AXIS'
View 'IOCHECK.SDF' 'EGIO.SDF' 'ENGOF.SDF' 'I/O'
View 'MENU79.SDF' 'EG79.SDF' 'ENGOF.SDF' 'LSD'
View 'MENU7B2.SDF' 'EGB2.SDF' 'ENGHB.SDF' 'PRE ALIGNMENT'
# Independent maker pages share a navigation-only footer; no original SDM actions.
$makerPages=@(
 @('MAKER1.SDF','MKV01.SDF','MakerData1'),@('MAKER2.SDF','MKV02.SDF','MakerData2'),
 @('MAKER3.SDF','MKV03.SDF','MakerData3'),@('MAKER4.SDF','MKV04.SDF','NCSData'),
 @('ANALOG1.SDF','MKV05.SDF','AnalogSet'),@('MAKER6.SDF','MKV06.SDF','AxisData'),
 @('MAKER7.SDF','MKV07.SDF','OptionData'),@('MAKER8.SDF','MKV08.SDF','ArmData'),
 @('MAKERHC1.SDF','MKV09.SDF','MakerHC1'),@('MAKER10.SDF','MKV10.SDF','MakerData10'))
foreach($page in $makerPages){
 View $page[0] $page[1] 'ENGOF.SDF' ($page[2]+' READ ONLY')
 $m=ReadSdf $page[1]
 $safeTitle='OFFLINE '+$page[2]+' - VIEW ONLY'
 $m=[regex]::Replace($m,'(?m)^(\^L00,[^\r\n]*?")[^"]*("[^\r\n]*)$',{param($hit)$hit.Groups[1].Value+$safeTitle+$hit.Groups[2].Value})
 $m=$m.Replace('MENUKEY=NOBUTTON.SDM','MENUKEY=MKVIEW.SDM')
 $m=$m.Replace('ENABLE *54',"ENABLE *54,*01,*02,*03,*04,*05,*06,*07,*08,*10`r`n?if SCMP `$OP_DBG YES`r`nENABLE *09`r`n?else`r`nDISABLE *09`r`n?endif")
 # Regular text is display-only; combo boxes become raw-value displays.
 $m=[regex]::Replace($m,'(?m)^\^T[^\r\n]*',{
  param($hit) $p=$hit.Value.Split(',');if($p.Length -gt 10 -and $p[7].Trim() -in 'N','S'){$p[10]='2'};$p -join ','
 })
 # R's trailing value is a grid binding option, not T's read-only flag.
 # Preserve grid bindings; no UPDATE_VM or save action can commit grid edits.
 if($page[0] -eq 'ANALOG1.SDF'){$m=$m.Replace('@MAIN',"%%1 DmRead `"`$ENV_DATA AVAL DAT`"`r`n%%0 SetAvalTitle `"0`"`r`n@MAIN")}
 $m=[regex]::Replace($m,'(?m)^\^D[^\r\n]*\r?\n','')
 $m=[regex]::Replace($m,'(?m)^\^C[^\r\n]*',{
  param($hit) $p=$hit.Value.Split(',');if($p.Length -gt 8){$id=$p[0].Substring(2);'^TQ'+$id+','+($p[1..4] -join ',')+',25,'+$p[6]+','+$p[7]+',20,'+$p[9]+',2,,RYL'}else{$hit.Value}
 })
 $m=[regex]::Replace($m,'\^C([0-9]+)','^TQ$1')
 # Checkbox captions and their current raw values are rendered without clickable controls.
 $m=[regex]::Replace($m,'(?m)^\^K[^\r\n]*',{
  param($hit) $p=[regex]::Split($hit.Value,',(?=(?:[^"]*"[^"]*")*[^"]*$)')
  if($p.Length -gt 8){$id=$p[0].Substring(2);$valueY=0;if(-not [int]::TryParse($p[3].Trim(),[ref]$valueY)){throw ('Non-numeric checkbox Y: '+$hit.Value)};$valueY+=20;'^LQ'+$id+','+($p[1..4] -join ',')+',20,'+$p[6]+',FONT2'+"`r`n"+'^TK'+$id+',,'+$p[2]+','+$valueY+',100,20,'+$p[7]+','+$p[8]+',12,*,2,,RYL'}else{$hit.Value}
 })
 $m=[regex]::Replace($m,'\^K([0-9]+)','^LQ$1')
 if($page[0] -eq 'MAKER10.SDF'){
  $info='^LINFO,,110,140,950,60,"This page originally contains maintenance utilities.",FONT3'+"`r`n"+'^LINF2,,110,220,950,60,"Utilities are disabled in offline viewing mode.",FONT3'+"`r`n"
  $m=$m.Replace('@FKEY',$info+'@FKEY')
 }
 WriteSdf $page[1] $m
}
# Render legacy FlexGrid data with ordinary read-only fields when the OCX is absent.
$hc=ReadSdf 'MKV09.SDF'
$hc=[regex]::Replace($hc,'(?m)^\^(?:G01|[XR][0-9]+),[^\r\n]*\^G01[^\r\n]*\r?\n','')
$hc=[regex]::Replace($hc,'(?m)^\^G01,[^\r\n]*\r?\n','')
$hcFields=''
for($i=0;$i -le 10;$i++){
 $y=115+29*$i
 $hcFields+=('^LH{0:D2},,860,{1},40,25,"{0}V",FONT2' -f $i,$y)+"`r`n"+('^TH{0:D2},,905,{1},100,25,NSD_ADJ[{0}],N,8,*,2,,RYL' -f $i,$y)+"`r`n"
}
$hc=$hc.Replace('@FKEY',$hcFields+'@FKEY')
WriteSdf 'MKV09.SDF' $hc
$analog=ReadSdf 'ANALOG1.SDF'
$columns=@([regex]::Matches($analog,'(?m)^\^R[0-9]+,\^G02,([^,]+),([NS]),') | ForEach-Object {[pscustomobject]@{Name=$_.Groups[1].Value.Trim();Type=$_.Groups[2].Value}})
$headers=@([regex]::Matches($analog,'(?m)^\^X[0-9]+,\^G02,COL,"([^"]*)"') | Select-Object -First 26 | ForEach-Object {$_.Groups[1].Value})
if($columns.Count -ne 26 -or $headers.Count -ne 26){throw 'Unexpected Analog grid schema'}
function AnalogPageName($row,$col){if($row -eq 0 -and $col -eq 0){'MKV05.SDF'}else{'MK5{0}{1}.SDF' -f $row,$col}}
for($rowPage=0;$rowPage -lt 5;$rowPage++){
 for($colPage=0;$colPage -lt 9;$colPage++){
  $a="@INIT`r`nSCRNTYPE=WORK`r`nSTATUS=BASIC.SDS`r`nMENUKEY=MKVIEW.SDM`r`n%%6 SetMinPanel`r`n@MAIN`r`nENABLE *01,*02,*03,*04,*05,*06,*07,*08,*09,*10,*54`r`nDISABLE ENT,*55,*56`r`n@FIELD`r`n"
  $a+=('^L00,,5,0,1260,40,"OFFLINE Analog - READ ONLY - Rows {0}-{1} / Columns {2}-{3}",FONT4,1,$TITLE_C,5,$TITLE_BACK_C' -f (1+12*$rowPage),(12+12*$rowPage),(1+3*$colPage),([math]::Min(26,3+3*$colPage)))+"`r`n"
  for($col=0;$col -lt 3;$col++){
   $index=$colPage*3+$col;if($index -ge 26){break};$x=110+330*$col
   $a+=('^LH{0},,{1},70,320,30,"{2}",FONT3' -f $col,$x,$headers[$index])+"`r`n"
   for($r=0;$r -lt 12;$r++){
    $slot=$rowPage*12+$r;$y=110+35*$r;$id=$col*12+$r
    $format=if($columns[$index].Type -eq 'S'){'60'}else{'12.4'}
    $a+=('^T{0:D2},,{1},{2},315,28,{3}[{4}],{5},{6},*,2,,RYL' -f $id,$x,$y,$columns[$index].Name,$slot,$columns[$index].Type,$format)+"`r`n"
   }
  }
  $a+='^B91,,110,565,200,55,"Previous rows",FONT3'+"`r`n"+'^B92,,330,565,200,55,"Next rows",FONT3'+"`r`n"+'^B93,,550,565,200,55,"Previous columns",FONT3'+"`r`n"+'^B94,,770,565,200,55,"Next columns",FONT3'+"`r`n"+'^B16,,1118,596,134,70,"",FONT7,1216'+"`r`n@FKEY`r`n^*54,MENU ENGOF.SDF`r`n^B16,=^*54`r`n"
  $a+='^B91,MENU '+(AnalogPageName (($rowPage+4)%5) $colPage)+"`r`n"+'^B92,MENU '+(AnalogPageName (($rowPage+1)%5) $colPage)+"`r`n"+'^B93,MENU '+(AnalogPageName $rowPage (($colPage+8)%9))+"`r`n"+'^B94,MENU '+(AnalogPageName $rowPage (($colPage+1)%9))+"`r`n@END`r`n"
  WriteSdf (AnalogPageName $rowPage $colPage) $a
 }
}
$nav="@INIT`r`nSCRNTYPE=MENUKEY`r`n@FIELD`r`n"
for($i=0;$i -lt $makerPages.Count;$i++){
 $x=58+170*($i%5);$y=15+75*[math]::Floor($i/5)
 if($i -eq 8){$nav+="?if SCMP `$OP_DBG YES`r`n"}
 $shortLabels=@('Data1','Data2','Data3','NCS','Analog','Axis','Option','Arm','HC','Data10')
 $nav+=('^B{0:D2},, {1},{2},134,70,"{3}",FONT7,21560,{4}' -f ($i+1),$x,$y,$shortLabels[$i],(1001+$i))+"`r`n"
 if($i -eq 8){$nav+="?endif`r`n"}
}
$nav+="@FKEY`r`n"
for($i=0;$i -lt $makerPages.Count;$i++){$nav+=('^*{0:D2},MENU {1}' -f ($i+1),$makerPages[$i][1])+"`r`n"+('^B{0:D2},=^*{0:D2}' -f ($i+1))+"`r`n"}
$nav+="@END`r`n"
WriteSdf 'MKVIEW.SDM' $nav
$s=ReadSdf 'MENU71LIST.SDF'
$s=$s.Replace('%%0 Initial,','').Replace('%%0 WMAuto "FDRESS SYOKI",','')
$s=$s.Replace('MENU MENU71.SDF','MENU EG71.SDF').Replace('MENU MENU71_CT.SDF','MENU EG71CT.SDF').Replace('MENU MENU70.SDF','MENU ENGOF.SDF')
WriteSdf 'EGLIST.SDF' $s
$s=ReadSdf 'MENU7B.SDF'
$s=[regex]::Replace($s,'(?m)^\^\*02,.*$','^*02,MENU EGB2.SDF')
$s=$s.Replace('MENU MENU70.SDF','MENU ENGOF.SDF').Replace('MENU MENU7B3.SDF','MENU EGB3.SDF')
WriteSdf 'ENGHB.SDF' $s
WriteSdf 'EGB3.SDF' ((ReadSdf 'MENU7B3.SDF').Replace('MENU MENU7B.SDF','MENU ENGHB.SDF'))
foreach($pair in @(@('MENU74.SDF','EG74.SDF'),@('DEVMENT.SDF','EGDEV.SDF'),@('MSCHE.SDF','EGSCH.SDF'),@('MENU7A.SDF','EG7A.SDF'))){WriteSdf $pair[1] ((ReadSdf $pair[0]).Replace('MENU MENU70.SDF','MENU ENGOF.SDF'))}
$s=ReadSdf 'MENU70.SDF'
$s=[regex]::Replace($s,'(?m)^\^\*02,.*$','^*02,%%0 ComClr,%%0 S_CLASS_CHK MENU72.SDF,MENU EG72.SDF')
$s=[regex]::Replace($s,'(?m)^\^\*03,.*$','^*03,%%0 ComClr,%%0 S_CLASS_CHK IOCHECK.SDF,MENU EGIO.SDF')
$s=[regex]::Replace($s,'(?m)^\^\*09,%%0 Initial[^\r\n]*','^*09,MENU EG79.SDF')
foreach($pair in @(@('MENU71LIST.SDF','EGLIST.SDF'),@('MENU74.SDF','EG74.SDF'),@('DEVMENT.SDF','EGDEV.SDF'),@('MSCHE.SDF','EGSCH.SDF'),@('MENU7A.SDF','EG7A.SDF'),@('MENU7B.SDF','ENGHB.SDF'))){$s=$s.Replace(('MENU '+$pair[0]),('MENU '+$pair[1]))}
$s=$s.Replace('GEM_PRIV MENU70.SDF','GEM_PRIV ENGOF.SDF').Replace('MENU MENU00.SDF','MENU MENUOF.SDF')
$s=[regex]::Replace($s,'(?m)^\^B15,%%1 DmRead[^\r\n]*','^B15,%%1 DmRead "$ENV_DATA MAKER DAT",%%1 DmRead "$ENV_DATA SETUP DAT",MENU MKV01.SDF')
WriteSdf 'ENGOF.SDF' $s
$path=Join-Path $dir 'MENUOF.SDF'
if(-not(Test-Path ($path+'.before-engineering.bak'))){Copy-Item $path ($path+'.before-engineering.bak')}
WriteSdf 'MENUOF.SDF' ((ReadSdf 'MENUOF.SDF').Replace('PASS_GO MENU70.SDF','PASS_GO ENGOF.SDF'))
[IO.File]::WriteAllLines((Join-Path $dir 'engineering-offline-files.txt'),$script:generated)
