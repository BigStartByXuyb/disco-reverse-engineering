! Created with toSDsfm(ver.1.00)
!*******************************************************************************
!*
!* FILE NAME : PRJOB0132.INC
!*
!*	■[コントロールジョブ／プロセスジョブ 関連画面] プロセス・ジョブ／操作画面[Details：詳細]
!*		※RCPPARNM/RCPPARVAL リスト表示部
!*
!*		◎更新履歴◎
!*		 [日付]				[名前]				[理由]
!*		------------------------------------------------------------------------
!*		　2009/10/27		 m.kitahira			 新規作成
!*		------------------------------------------------------------------------
!*
!*******************************************************************************
@INIT
SCRNTYPE=WORK

!*** 初期化 ********** Start *
SSET L_RcpParNM:5		""
SSET NMA_L_RcpParNM_NMA[0] ""
SSET NMA_L_RcpParNM_NMA[1] ""
!*** 初期化 ************ End *

@MAIN

@FIELD.JAPANESE

@FIELD.S_CHINESE

@FIELD.T_CHINESE

@FIELD

@FIELD.COMMON
!****************************
!* Label & List
!****************************
!RCPPARNM/RCPPARVAL List
^F03,,105,190, 830, 450,"RCPParNM/RCPParVal List"
^L12,^F03,125,220, 308,  25," RCPParNM"				,FONT1,0,"NWH",4,"RGB",0,,,,0,0,160
^L13,^L12,435,220, 475,  25," RCPParVal"				,FONT1,0,"NWH",4,"RGB",0,,,,0,0,160
^A02,^F03,125,245, 785, 370, $ListFilePath:5,$LISTFILE_PJ_D_RCP:5,2,L_RcpParNM:5,1,FONT19,25,1,10,25,0

@FKEY

@LOOP

@END
