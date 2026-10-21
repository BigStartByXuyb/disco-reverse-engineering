! Created with toSDsfm(ver.1.00)
!*******************************************************************************
!*
!* FILE NAME : CTLJOB0121.INC
!*
!*	■[コントロールジョブ／プロセスジョブ 関連画面] コントロール・ジョブ／操作画面[Details：詳細]
!*		※ATTRID/ATTRDATA リスト表示部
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
SSET L_ATTRID:5		""
SSET NMA_L_ATTRID_NMA[0] ""
SSET NMA_L_ATTRID_NMA[1] ""
!*** 初期化 ************ End *

@MAIN

@FIELD.JAPANESE

@FIELD.S_CHINESE

@FIELD.T_CHINESE

@FIELD

@FIELD.COMMON
!****************************
!* Frame
!****************************
!ATTRID/ATTRDATA List
^F02,,105,170, 830, 480,"ATTRID/ATTRDATA List"

!****************************
!* Label (Item Name)
!****************************
^L51,^F02,115,200, 220,  25 ,"ProcessOrderMgmt"
^L52,^L51,525,200, 120,  25 ,"StartMethod"

!****************************
!* Label (Value)
!****************************
^L61,^L51,315,195, 190,  25 ,$CJ_OD_ProcOrderMgmt:5	,FONT1,0,"",4,"NWH",3
^L62,^L52,655,195, 270,  25 ,$CJ_OD_StartMethod:5		,FONT1,0,"",4,"NWH",3

@FKEY
!ProcessingCtrlSpec
^B50,KEYSIM ^N200, NSET CJ_ATTR_LIST:5 1, UPDATE_VM, MENU CTLJOB012.SDF
!CarrierInputSpec
^B51,KEYSIM ^N201, NSET CJ_ATTR_LIST:5 2, UPDATE_VM, MENU CTLJOB012.SDF
!MtrlOutSpec
^B52,KEYSIM ^N202, NSET CJ_ATTR_LIST:5 3, UPDATE_VM, MENU CTLJOB012.SDF
!PauseEvent
^B53,KEYSIM ^N203, NSET CJ_ATTR_LIST:5 4, UPDATE_VM, MENU CTLJOB012.SDF

@LOOP

@END
