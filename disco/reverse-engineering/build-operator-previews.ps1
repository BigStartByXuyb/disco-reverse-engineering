$ErrorActionPreference='Stop'
$dir='C:\Disco\6000\cver\360\sdf'
$enc=[Text.Encoding]::GetEncoding(28591)
foreach($i in 2,5){
 $source='MENU5{0}.SDF' -f $i
 $s=$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir $source)))
 $fields=$s.Substring($s.IndexOf('@FIELD.'),$s.IndexOf('@FKEY')-$s.IndexOf('@FIELD.'))
 $fields=[regex]::Replace($fields,'(?m)^\^B16,.*\r?\n','')
 $fields=$fields.Replace('@FIELD.COMMON',"@FIELD.COMMON`r`n"+'^LOF,,5,0,1260,40,"OFFLINE MEASUREMENT F'+$i+' - VIEW ONLY",FONT4,1,$TITLE_C,5,$TITLE_BACK_C')
 $head="@INIT`r`nSCRNTYPE=WORK`r`nSTATUS=BASIC.SDS`r`nMENUKEY=NOBUTTON.SDM`r`n%%6 SetMinPanel`r`nSSET UNIT `$UNIT_MODE`r`n@MAIN`r`nDISABLE *01,*02,*03,*04,*05,*06,*07,*08,*09,*10,*55,*56,ENT`r`nENABLE *54`r`n"
 $tail="`r`n"+'^B16,^F02,1118,596,134,70,"",FONT7,1216'+"`r`n@FKEY`r`n^*54,MENU OPEROFS.SDF`r`n^B16,=^*54`r`n@END`r`n"
 [IO.File]::WriteAllBytes((Join-Path $dir ('OV5{0}.SDF' -f $i)),$enc.GetBytes($head+$fields+$tail))
}
$s=$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir 'MENU50.SDF')))
foreach($i in 2,5){$s=[regex]::Replace($s,('(?m)^\^\*0{0},.*$' -f $i),('^*0{0},%%0 ComClr,%%0 S_CLASS_CHK MENU52.SDF,MENU OV5{0}.SDF' -f $i))}
$s=$s.Replace('MENU MENU00.SDF','MENU MENUOF.SDF')
[IO.File]::WriteAllBytes((Join-Path $dir 'OPEROFS.SDF'),$enc.GetBytes($s))
$p=Join-Path $dir 'MENUOF.SDF'
if(-not(Test-Path ($p+'.before-operator.bak'))){Copy-Item $p ($p+'.before-operator.bak')}
$s=$enc.GetString([IO.File]::ReadAllBytes($p)).Replace('PASS_GO MENU50.SDF','PASS_GO OPEROFS.SDF')
[IO.File]::WriteAllBytes($p,$enc.GetBytes($s))
