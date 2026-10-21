! Created with toSDsfm(ver.1.00)
@INIT
SCRNTYPE=WORK

!*** èâä˙âª ********** Start *
SSET L_PRJobID:5		""
!*** èâä˙âª ************ End *

@MAIN

@FIELD.JAPANESE

@FIELD.S_CHINESE

@FIELD.T_CHINESE

@FIELD

@FIELD.COMMON
!****************************
!* Label & List
!****************************
!Process Job List
^F03,, 15,230, 725, 430,"Process Job List"		,FONT7
^L41,^F03, 25,255, 113,  25," Date"					,FONT11,0,"NWH",4,"RGB",0,,,,0,0,160
^L42,^L41,140,255, 263,  25," PRJobID"				,FONT11,0,"NWH",4,"RGB",0,,,,0,0,160
^L43,^L42,405,255, 334,  25," RecID"					,FONT11,0,"NWH",4,"RGB",0,,,,0,0,160
^A02,^F03, 25,280, 713, 372,".\"						,$LISTFILE_CJ_D_PJ:5,3,L_PRJobID:5,2,FONT19,25,1,10,25,0

@FKEY

@LOOP

@END
