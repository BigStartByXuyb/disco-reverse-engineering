$ErrorActionPreference='Stop'
$dir='C:\Disco\6000\cver\360\sdf'
$enc=[Text.Encoding]::GetEncoding(28591)
foreach($i in 2,3,5,8){
 $src='MENU4{0}.SDF' -f $i
 $s=$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir $src)))
 $from=$s.IndexOf('@FIELD.');$to=$s.IndexOf('@FKEY')
 if($from -lt 0 -or $to -lt $from){throw "Missing field block: $src"}
 $fields=$s.Substring($from,$to-$from)
 $fields=[regex]::Replace($fields,'(?m)^\^B16,.*\r?\n','')
 $fields=$fields.Replace('@FIELD.COMMON',"@FIELD.COMMON`r`n"+'^LOF,,5,0,1260,40,"OFFLINE BLADE F'+$i+' - VIEW ONLY",FONT4,1,$TITLE_C,5,$TITLE_BACK_C')
 $head="@INIT`r`nSCRNTYPE=WORK`r`nSTATUS=BASIC.SDS`r`nMENUKEY=NOBUTTON.SDM`r`n%%6 SetMinPanel`r`n@MAIN`r`nDISABLE *01,*02,*03,*04,*05,*06,*07,*08,*09,*10,*55,*56,*96,ENT`r`nENABLE *54`r`n"
 $tail="`r`n"+'^B16,^F02,1118,596,134,70,"",FONT7,1216'+"`r`n@FKEY`r`n^*54,MENU BLADEOF.SDF`r`n^B16,=^*54`r`n@END`r`n"
 [IO.File]::WriteAllBytes((Join-Path $dir ('BV{0:D2}.SDF' -f $i)),$enc.GetBytes($head+$fields+$tail))
}
$menu=$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir 'MENU40.SDF')))
foreach($i in 2,3,5,8){$menu=[regex]::Replace($menu,('(?m)^\^\*{0:D2},.*$' -f $i),('^*{0:D2},MENU BV{0:D2}.SDF' -f $i))}
# These existing pages have a fixed return to MENU40; copies only adjust that return.
foreach($i in 4,7){
 $src='MENU4{0}.SDF' -f $i
 $s=$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir $src)))
 $s=$s.Replace('MENU MENU40.SDF','MENU BLADEOF.SDF')
 [IO.File]::WriteAllBytes((Join-Path $dir ('BR{0:D2}.SDF' -f $i)),$enc.GetBytes($s))
}
$menu=$menu.Replace('MENU MENU44.SDF','MENU BR04.SDF').Replace('PASS_GO MENU47.SDF','PASS_GO BR07.SDF')
foreach($pair in @(@('MENU440.SDF','BV440.SDF'),@('MENU440FLAT.SDF','BV44FLT.SDF'))){
 $s=$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir $pair[0])))
 $fields=$s.Substring($s.IndexOf('@FIELD.'),$s.IndexOf('@FKEY')-$s.IndexOf('@FIELD.'))
 $fields=[regex]::Replace($fields,'(?m)^\^B16,.*\r?\n','')
 $fields=$fields.Replace('@FIELD.COMMON',"@FIELD.COMMON`r`n"+'^LOF,,5,0,1260,40,"OFFLINE DRESS PROGRAM - VIEW ONLY",FONT4,1,$TITLE_C,5,$TITLE_BACK_C')
 $head="@INIT`r`nSCRNTYPE=WORK`r`nSTATUS=BASIC.SDS`r`nMENUKEY=NOBUTTON.SDM`r`n%%6 SetMinPanel`r`nSSET UNIT `$UNIT_DRS`r`n@MAIN`r`nDISABLE *01,*02,*03,*04,*05,*06,*07,*08,*09,*10,*55,*56,*80,ENT`r`nENABLE *54`r`n"
 $tail="`r`n"+'^B16,^F02,1118,596,134,70,"",FONT7,1216'+"`r`n@FKEY`r`n^*54,MENU BR04.SDF`r`n^B16,=^*54`r`n@END`r`n"
 [IO.File]::WriteAllBytes((Join-Path $dir $pair[1]),$enc.GetBytes($head+$fields+$tail))
}
$path=Join-Path $dir 'BR04.SDF'
$s=$enc.GetString([IO.File]::ReadAllBytes($path))
$s=$s.Replace('^ENT,%%0 VacCheck 1,%%0 WMAuto "COMMON MSPOS",UPDATE_VM,','^ENT,UPDATE_VM,')
$s=$s.Replace('Drs MENU440FLAT.SDF','Drs BV44FLT.SDF').Replace('Drs MENU440.SDF','Drs BV440.SDF')
[IO.File]::WriteAllBytes($path,$enc.GetBytes($s))
$menu=$menu.Replace('MENU MENU00.SDF','MENU MENUOF.SDF')
[IO.File]::WriteAllBytes((Join-Path $dir 'BLADEOF.SDF'),$enc.GetBytes($menu))
$path=Join-Path $dir 'MENUOF.SDF'
if(-not(Test-Path ($path+'.before-blade.bak'))){Copy-Item $path ($path+'.before-blade.bak')}
$main=$enc.GetString([IO.File]::ReadAllBytes($path)).Replace('MENU MENU40.SDF','MENU BLADEOF.SDF')
[IO.File]::WriteAllBytes($path,$enc.GetBytes($main))
