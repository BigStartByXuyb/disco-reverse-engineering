! Created with toSDsfm(ver.1.00)
@INIT
SCRNTYPE=WORK

!*** èâä˙âª ********** Start *
SSET L_CarrierID:5		""
!*** èâä˙âª ************ End *


@MAIN


@FIELD.JAPANESE

@FIELD.S_CHINESE

@FIELD.T_CHINESE


@FIELD.COMMON
!****************************
!* Label & List
!****************************
!CARRIERID List
^F02,,115,210,725,430,"CARRIERID List"			,FONT7
^L41,^F02, 20,235,713, 25," CARRIERID"				,FONT11,0,"NWH",4,"RGB",0,,,,0,0,160
^A01,^F02, 20,260,713,372,".\"						,$LISTFILE_CJ_D_CARR:5,1,L_CarrierID:5,1,FONT19,25,1,10,25,0


@FKEY


@LOOP


@END
