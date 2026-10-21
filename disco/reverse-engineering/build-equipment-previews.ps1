$ErrorActionPreference='Stop'
$dir='C:\Disco\6000\cver\360\sdf'
$enc=[Text.Encoding]::GetEncoding(28591)
$script:generated=[Collections.Generic.List[string]]::new()
function ReadSdf($name){$enc.GetString([IO.File]::ReadAllBytes((Join-Path $dir $name)))}
function WriteSdf($name,$text){[IO.File]::WriteAllBytes((Join-Path $dir $name),$enc.GetBytes($text));if(-not $script:generated.Contains($name)){$script:generated.Add($name)}}
function View($source,$target,$back,$label){
 $s=ReadSdf $source
 $start=$s.IndexOf('@FIELD');$end=$s.IndexOf('@FKEY')
 if($start -lt 0 -or $end -lt $start){throw "Missing fields: $source"}
 $fields=$s.Substring($start,$end-$start)
 $fields=[regex]::Replace($fields,'(?m)^\^B16,.*\r?\n','')
 $fields=$fields.Replace('@FIELD.COMMON',"@FIELD.COMMON`r`n"+'^LOF,,5,0,1260,40,"OFFLINE '+$label+' - VIEW ONLY",FONT4,1,$TITLE_C,5,$TITLE_BACK_C')
 $head="@INIT`r`nSCRNTYPE=WORK`r`nSTATUS=BASIC.SDS`r`nMENUKEY=NOBUTTON.SDM`r`n%%6 SetMinPanel`r`nSSET UNIT `$UNIT_MODE`r`n@MAIN`r`nDISABLE *01,*02,*03,*04,*05,*06,*07,*08,*09,*10,*55,*56,*80,*81,*96,ENT`r`nENABLE *54`r`n"
 $tail="`r`n"+'^B16,^F02,1118,596,134,70,"",FONT7,1216'+"`r`n@FKEY`r`n^*54,MENU $back`r`n^B16,=^*54`r`n@END`r`n"
 WriteSdf $target ($head+$fields+$tail)
}
$targets=@{3='MENU63.SDF';4='MENU64.SDF';5='FSD_MEASURE.SDF';8='MENU68SEL.SDF';9='MENU69.SDF'}
foreach($i in $targets.Keys){View $targets[$i] ('EV{0:D2}.SDF' -f $i) 'EQUIPOF.SDF' ('EQUIPMENT F'+$i)}
View 'MENU62.SDF' 'EV62.SDF' 'ER02.SDF' 'ALIGNMENT WITH WORK'
View 'MENU621.SDF' 'EV621.SDF' 'ER02.SDF' 'ALIGNMENT WITHOUT WORK'
$s=ReadSdf 'MENU620.SDF'
$s=[regex]::Replace($s,'(?m)^\^\*80,.*$','^*80,MENU EV62.SDF')
$s=[regex]::Replace($s,'(?m)^\^\*81,.*$','^*81,MENU EV621.SDF')
WriteSdf 'ER02.SDF' ($s.Replace('MENU MENU60.SDF','MENU EQUIPOF.SDF'))
# Analog input is a data display; retain its original reading and layout, adjust return only.
WriteSdf 'ER06.SDF' ((ReadSdf 'ANALOG_USR.SDF').Replace('MENU MENU60.SDF','MENU EQUIPOF.SDF'))
foreach($n in 2,3,4){WriteSdf ('EA0'+$n+'.SDF') ((ReadSdf ('ANALOG_USR'+$n+'.SDF')).Replace('MENU MENU60.SDF','MENU EQUIPOF.SDF').Replace(('MENUKEY=ANALOG_USR'+$n+'.SDM'),('MENUKEY=EA0'+$n+'.SDM')))}
foreach($pair in @(@('ANALOG_USR.SDM','EA06.SDM'),@('ANALOG_USR2.SDM','EA02.SDM'),@('ANALOG_USR3.SDM','EA03.SDM'),@('ANALOG_USR4.SDM','EA04.SDM'))){
 $analogKeys=(ReadSdf $pair[0]).Replace('MENU ANALOG_USR.SDF','MENU ER06.SDF')
 foreach($n in 2,3,4){$analogKeys=$analogKeys.Replace(('MENU ANALOG_USR'+$n+'.SDF'),('MENU EA0'+$n+'.SDF'))}
 WriteSdf $pair[1] $analogKeys
}
WriteSdf 'ER06.SDF' ((ReadSdf 'ER06.SDF').Replace('MENUKEY=ANALOG_USR.SDM','MENUKEY=EA06.SDM'))
WriteSdf 'ER01.SDF' ((ReadSdf 'MENU61.SDF').Replace('MENU MENU60.SDF','MENU EQUIPOF.SDF'))
$half=ReadSdf 'MENU6B.SDF'
foreach($pair in @(@('01','MENU6HC_NSD.SDF'),@('02','MENU6HC_PREALIGN.SDF'),@('03','MENU6HC_FOUP.SDF'))){
 $target='EH'+$pair[0]+'.SDF'
 View $pair[1] $target 'ER11.SDF' ('HALFCUT '+$pair[0])
 $half=[regex]::Replace($half,('(?m)^\^B{0},%%.+$' -f $pair[0]),('^B{0},MENU {1}' -f $pair[0],$target))
}
WriteSdf 'ER11.SDF' ($half.Replace('MENU MENU60.SDF','MENU EQUIPOF.SDF'))
View 'MENU67.SDF' 'EV67.SDF' 'EQUIPOF.SDF' 'WATER OPENING'
View 'WATER_FLOW_CTRL.SDF' 'EVFLOW.SDF' 'EQUIPOF.SDF' 'WATER FLOW'
# Preserve configured option visibility, replace device actions with independent views.
$opts=@{1='MENU66.SDF';2='CDUMENT.SDF';3='ATOMIZING.SDF';4='UVMENT.SDF';5='SCIMENT.SDF';6='DWRMNT.SDF';7='SPDLOFSADJ.SDF';8='BCRMENT.SDF';10='MENU611.SDF'}
$s=ReadSdf 'MENU610.SDF'
foreach($i in $opts.Keys){
 $target='EO{0:D2}.SDF' -f $i
 View $opts[$i] $target 'ER10.SDF' ('OPTION F'+$i)
 $s=[regex]::Replace($s,('(?m)^\^\*{0:D2},.+$' -f $i),('^*{0:D2},MENU {1}' -f $i,$target))
}
View 'UVLEDMENT.SDF' 'EOUVLED.SDF' 'ER10.SDF' 'UV LED'
# The first branch is UV LED, the second ordinary UV.
$s=([regex]'\^\*04,MENU EO04\.SDF').Replace($s,'^*04,MENU EOUVLED.SDF',1)
WriteSdf 'ER10.SDF' ($s.Replace('MENU MENU60.SDF','MENU EQUIPOF.SDF'))
$s=ReadSdf 'MENU60.SDF'
$s=[regex]::Replace($s,'(?m)^%%0 RunProc "WATER OFF cm"\r?\n','')
foreach($i in $targets.Keys){$s=[regex]::Replace($s,('(?m)^\^\*{0:D2},.+$' -f $i),('^*{0:D2},%%0 ComClr,%%0 S_CLASS_CHK {1},MENU EV{0:D2}.SDF' -f $i,$targets[$i]))}
$s=$s.Replace('MENU MENU620.SDF','MENU ER02.SDF').Replace('MENU ANALOG_USR.SDF','MENU ER06.SDF').Replace('MENU MENU610.SDF','MENU ER10.SDF')
$s=$s.Replace('BEFORESDF MENU60.SDF','BEFORESDF EQUIPOF.SDF').Replace('MENU MENU61.SDF','MENU ER01.SDF').Replace('MENU MENU6B.SDF','MENU ER11.SDF')
$s=$s.Replace('MENU MENU67.SDF','MENU EV67.SDF').Replace('MENU WATER_FLOW_CTRL.SDF','MENU EVFLOW.SDF').Replace('MENU MENU00.SDF','MENU MENUOF.SDF')
WriteSdf 'EQUIPOF.SDF' $s
$p=Join-Path $dir 'MENUOF.SDF'
if(-not(Test-Path ($p+'.before-equipment.bak'))){Copy-Item $p ($p+'.before-equipment.bak')}
WriteSdf 'MENUOF.SDF' ((ReadSdf 'MENUOF.SDF').Replace('MENU MENU60.SDF','MENU EQUIPOF.SDF').Replace('PASS_GO MENU60.SDF','PASS_GO EQUIPOF.SDF'))
[IO.File]::WriteAllLines((Join-Path $dir 'equipment-offline-files.txt'),$script:generated)
