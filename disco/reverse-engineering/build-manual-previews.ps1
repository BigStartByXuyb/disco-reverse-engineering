$ErrorActionPreference='Stop'
$dir='C:\Disco\6000\cver\360\sdf'
$enc=[Text.Encoding]::GetEncoding(28591)
$map=@(
 @('Load / pre-UV','MENU21.SDF','FULLAUTO LOAD'),
 @('Teach','MENU221.SDF',''),@('Alignment','MENU23.SDF',''),
 @('Auto cutting','MENU24.SDF',''),@('Semi-auto cutting','MENU25.SDF',''),
 @('Move work to cleaning','','FULLAUTO TOCLN'),@('Clean','','CLEAN MANUAL'),
 @('Unload','','FULLAUTO UNLOAD'),@('Unload all','','FULLAUTO ALLUNLOAD'),
 @('Process without cutting','PROCESS.SDF',''),@('UV option','MANU_UV.SDF',''),
 @('Keep work wet option','KEEPWKWET.SDF',''),@('Idling','MANU_IDLING.SDF',''),
 @('Unload and clean all','','FULLAUTO ALLUNLOAD CLN')
)
$rows=@()
for($i=1;$i -le 14;$i++){
 $item=$map[$i-1];$name='MV{0:D2}.SDF' -f $i
 $header="@INIT`r`nSCRNTYPE=WORK`r`nSTATUS=BASIC.SDS`r`nMENUKEY=NOBUTTON.SDM`r`n%%6 SetMinPanel`r`n@MAIN`r`nDISABLE *01,*02,*03,*04,*05,*06,*07,*08,*09,*10,*11,*12,*13,*14,*56,ENT`r`nENABLE *54`r`n"
 if($item[1]){
  $source=$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir $item[1])))
  $from=$source.IndexOf('@FIELD.');if($from -lt 0){$from=$source.IndexOf('@FIELD')}
  $to=$source.IndexOf('@FKEY');if($from -lt 0 -or $to -lt $from){throw "Missing field block: $($item[1])"}
  $fields=$source.Substring($from,$to-$from)
  # Keep layout controls, but discard all action sections. Remove original exit to use one reliable return binding.
  $fields=[regex]::Replace($fields,'(?m)^\^B16,.*\r?\n','')
  $title='OFFLINE F{0:D2} - {1}' -f $i,$item[0]
  $fields=$fields.Replace('@FIELD.COMMON','@FIELD.COMMON'+"`r`n"+'^LOF,,5,0,1260,40,"'+$title+'",FONT4,1,$TITLE_C,5,$TITLE_BACK_C')
 }else{
  $title='OFFLINE F{0:D2} - {1}' -f $i,$item[0]
  $fields="@FIELD`r`n"+'^L00,,5,0,1260,40,"'+$title+'",FONT4,1,$TITLE_C,5,$TITLE_BACK_C'+"`r`n"+'^L01,^F01,120,100,950,50,"Original entry sends a machine command; it has no separate operation page.",FONT3'+"`r`n"+'^L02,^F01,120,180,950,50,"Command: '+$item[2]+'",FONT3'+"`r`n"+'^L03,^F01,120,260,950,50,"Offline information only. No command is sent.",FONT3'+"`r`n@FIELD.COMMON`r`n"
 }
 $tail="`r`n"+'^B16,^F02,1118,596,134,70,"",FONT7,1216'+"`r`n@FKEY`r`n^*54,MENU MAN_VIEW.SDF`r`n^B16,=^*54`r`n@END`r`n"
 [IO.File]::WriteAllBytes((Join-Path $dir $name),$enc.GetBytes($header+$fields+$tail))
 $rows+=[pscustomobject]@{Key="F$i";Preview=$name;Source=$item[1];Command=$item[2];Type=$(if($item[1]){'Layout preview'}else{'Command information'})}
}
$p=Join-Path $dir 'MAN_VIEW.SDF'
if(-not(Test-Path ($p+'.before-subpages.bak'))){Copy-Item $p ($p+'.before-subpages.bak')}
$menu=$enc.GetString([IO.File]::ReadAllBytes(($p+'.before-subpages.bak')))
$menu=[regex]::Replace($menu,'(?m)^\^B(?:0[1-9]|1[0-4]),.*\r?\n','')
$buttons='';$keys=''
$originalMenu=$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir 'MENU20.SDF')))
$chineseFields=[regex]::Match($originalMenu,'(?s)@FIELD.S_CHINESE(.*?)@FIELD.T_CHINESE').Groups[1].Value
for($i=1;$i -le 14;$i++){
 $x=110+200*(($i-1)%5);$y=80+200*[math]::Floor(($i-1)/5)
 $buttonSource=if($i -in 12,13){$chineseFields}else{$originalMenu}
 $button=[regex]::Match($buttonSource,('(?m)^\^B{0:D2},[^\r\n]*' -f $i)).Value
 if(-not $button){throw "Original icon button missing: F$i"}
 $buttons+=$button+"`r`n"
 $keys+='^B{0:D2},MENU MV{0:D2}.SDF' -f $i;$keys+="`r`n"
 $keys+='^*{0:D2},MENU MV{0:D2}.SDF' -f $i;$keys+="`r`n"
}
$menu=$menu.Replace('@FKEY',$buttons+"@FKEY`r`n"+$keys)
$menu=[regex]::Replace($menu,'(?m)^DISABLE .*$', 'DISABLE ENT,*31,*32,*51,*52,*53,*55,*56,*57,*70,*71,*72,*73,*74,*75')
$menu=$menu.Replace('ENABLE *54','ENABLE *01,*02,*03,*04,*05,*06,*07,*08,*09,*10,*11,*12,*13,*14,*54')
[IO.File]::WriteAllBytes($p,$enc.GetBytes($menu))
$rows | Export-Csv 'C:\Disco\reverse-engineering\manual-preview-map.csv' -NoTypeInformation -Encoding utf8
$rows | Format-Table


