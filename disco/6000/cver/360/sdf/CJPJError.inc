! Created with toSDsfm(ver.1.00)
!*******************************************************************************
!*
!* FILE NAME : CJPJError.INC
!*
!*	■[コントロールジョブ／プロセスジョブ 関連画面] エラーメッセージ表示
!*
!*		◎更新履歴◎
!*		 [日付]				[名前]				[理由]
!*		------------------------------------------------------------------------
!*		　2009/12/17		 m.kitahira			 新規作成
!*		------------------------------------------------------------------------
!*
!*******************************************************************************
@INIT
SCRNTYPE=WORK

!ﾒｯｾｰｼﾞﾎﾞｯｸｽの設定
!!ﾒｯｾｰｼﾞ関連設定!!
NSET DlgHeight 230			!ﾒｯｾｰｼﾞ表示高さ
NSET DlgWidth 500			!ﾒｯｾｰｼﾞ表示高さ
NSET DlgMCount 3			!ﾒｯｾｰｼﾞ数
NSET DlgMStrLen 100			!ﾒｯｾｰｼﾞ文字数
SSET DlgMString[0] ""		!ﾀｲﾄﾙ
SSET DlgMString[1] ""		!ﾒｯｾｰｼﾞ1
SSET DlgMString[2] ""		!ﾒｯｾｰｼﾞ2
SSET DlgMString[3] ""		!ﾒｯｾｰｼﾞ3
!!ﾎﾞﾀﾝ関連設定!!
NSET DlgBCount 1			!ﾎﾞﾀﾝ数
NSET DlgBHeight 40			!ﾎﾞﾀﾝ表示高さ
NSET DlgBWidth 80			!ﾎﾞﾀﾝ表示高さ
SSET DlgBString[0] "OK"		!ﾎﾞﾀﾝ名称
!!ﾌｫﾝﾄ設定!!
NSET DlgFSize[0] 12
NSET DlgFSize[1] 12
NSET DlgFSize[2] 12
NSET DlgFSize[3] 12
NSET DlgFSize[4] 12
NSET DlgFWeight[0] 1000
NSET DlgFWeight[1] 1000
NSET DlgFWeight[2] 1000
NSET DlgFWeight[3] 1000
NSET DlgFWeight[4] 1000


@MAIN


@FIELD.COMMON


@FKEY
!ｴﾗｰﾒｯｾｰｼﾞ設定(共通)
^N901, UPDATE_VM, SSET $ErrorMsgTitle:5 $CJPJ_ERRORTITLE[#CJPJ_ErrNo:5]:5, SSET ErrorMsg1:5 $CJPJ_ERRORMSG[#CJPJ_ErrNo:5]:5, SSET ErrorMsg2:5 "", SSET ErrorMsg3:5 "", KEYSIM ^N998
!ｴﾗｰﾒｯｾｰｼﾞ設定(ControlJob関連)
^N902, UPDATE_VM, SSET $ErrorMsgTitle:5 $CJ_ERRORTITLE[#CJPJ_ErrNo:5]:5, SSET ErrorMsg1:5 $CJ_ERRORMSG[#CJPJ_ErrNo:5]:5, SSET ErrorMsg2:5 "", SSET ErrorMsg3:5 "", KEYSIM ^N998
!ｴﾗｰﾒｯｾｰｼﾞ設定(ProcessJob関連)
^N903, UPDATE_VM, SSET $ErrorMsgTitle:5 $PJ_ERRORTITLE[#CJPJ_ErrNo:5]:5, SSET ErrorMsg1:5 $PJ_ERRORMSG[#CJPJ_ErrNo:5]:5, SSET ErrorMsg2:5 "", SSET ErrorMsg3:5 "", KEYSIM ^N998
!ｴﾗｰﾒｯｾｰｼﾞ設定(Carrier関連)
^N904, UPDATE_VM, SSET $ErrorMsgTitle:5 $CARRIER_ERRORTITLE[#CJPJ_ErrNo:5]:5, SSET ErrorMsg1:5 $CARRIER_ERRORMSG[#CJPJ_ErrNo:5]:5, SSET ErrorMsg2:5 "", SSET ErrorMsg3:5 "", KEYSIM ^N998

!ｴﾗｰﾒｯｾｰｼﾞ設定(GEM関連)
!^*FE, UPDATE_VM, NNCP #EQC_ACKA 0 && SSET ErrorMsgTitle:5 $CJPJ_GEMERRORTITLE[0]:5, %%10 StrCatFunc "[ErrorCode] " #EQC_ERRCODE[0] ErrorMsg1, SSET ErrorMsg2:5 $EQC_ERRTEXT[0], SSET ErrorMsg3:5 "", KEYSIM ^N998
!^*FF, UPDATE_VM, NNCP #EQP_ACKA 1 && SSET ErrorMsgTitle:5 $CJPJ_GEMERRORTITLE[1]:5, %%10 StrCatFunc "[ErrorCode] " #EQP_ERRCODE[0] ErrorMsg1, SSET ErrorMsg2:5 $EQP_ERRTEXT[0], SSET ErrorMsg3:5 "", KEYSIM ^N998
^*FE, UPDATE_VM, NNCP #EQC_ACKA 0 && SSET ErrorMsgTitle:5 $CJPJ_GEMERRORTITLE[0]:5, %%10 StrCatFunc "[ErrorCode] " #EQC_ERRCODE[0] ErrorMsg1, SSET ErrorMsg2:5 $EQC_ERRTEXT[0], SSET ErrorMsg3:5 "", KEYSIM ^N998 || KEYSIM ^N990
^*FF, UPDATE_VM, NNCP #EQP_ACKA 1 && SSET ErrorMsgTitle:5 $CJPJ_GEMERRORTITLE[1]:5, %%10 StrCatFunc "[ErrorCode] " #EQP_ERRCODE[0] ErrorMsg1, SSET ErrorMsg2:5 $EQP_ERRTEXT[0], SSET ErrorMsg3:5 "", KEYSIM ^N998 || KEYSIM ^N990


!ｴﾗｰﾒｯｾｰｼﾞ表示処理(共通)
!_NO_MORE_ERR_MSGBOX >>>>>
!^N998, SSET DlgMString[0] $ErrorMsgTitle:5, SSET DlgMString[1] $ErrorMsg1:5, SSET DlgMString[2] $ErrorMsg2:5, SSET DlgMString[3] $ErrorMsg3:5, %%12 "1", KEYSIM ^N999
^N998, SSET DlgMString[0] $ErrorMsgTitle:5, SSET DlgMString[1] $ErrorMsg1:5, SSET DlgMString[2] $ErrorMsg2:5, SSET DlgMString[3] $ErrorMsg3:5, KEYSIM ^N999
!_NO_MORE_ERR_MSGBOX <<<<<
^N999, SSET ErrorMsgTitle:5 "", SSET ErrorMsg:5 "", SSET DlgMString[0] "", SSET DlgMString[1] "", SSET DlgMString[2] "", SSET DlgMString[3] "", NSET CJPJ_ErrNo:5 0, READ_VMTEXT,KEYSIM ^N990
^N990, SCMP $PRESENT_SDF "PRJOB012.SDF" && KEYSIM ^N120,READ_VM || KEYSIM ^N991
^N991, SCMP $PRESENT_SDF "PRJOB01.SDF" && KEYSIM ^N100 ,READ_VM || KEYSIM ^N992
^N992, SCMP $PRESENT_SDF "CTLJOB01.SDF" && KEYSIM ^N100 ,READ_VM || KEYSIM ^N993
^N993, SCMP $PRESENT_SDF "PRJOB011.SDF" && KEYSIM ^N120 ,READ_VM || KEYSIM ^N994
^N994, SCMP $PRESENT_SDF "CTLJOB011.SDF" && KEYSIM ^N120 ,READ_VM


@LOOP

@END
