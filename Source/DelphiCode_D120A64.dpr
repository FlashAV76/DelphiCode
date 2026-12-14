{******************************************************************************}
{                       CnPack For Delphi/C++Builder                           }
{                     中国人自己的开放源码第三方开发包                         }
{                   (C)Copyright 2001-2026 CnPack 开发组                       }
{                   ------------------------------------                       }
{                                                                              }
{            本开发包是开源的自由软件，您可以遵照 CnPack 的发布协议来修        }
{        改和重新发布这一程序。                                                }
{                                                                              }
{            发布这一开发包的目的是希望它有用，但没有任何担保。甚至没有        }
{        适合特定目的而隐含的担保。更详细的情况请参阅 CnPack 发布协议。        }
{                                                                              }
{            您应该已经和开发包一起收到一份 CnPack 发布协议的副本。如果        }
{        还没有，可访问我们的网站：                                            }
{                                                                              }
{            网站地址：https://www.cnpack.org                                  }
{            电子邮件：master@cnpack.org                                       }
{                                                                              }
{******************************************************************************}

library DelphiCode_D120A64;

{$WEAKLINKRTTI ON}
{$RTTI EXPLICIT METHODS([]) PROPERTIES([]) FIELDS([])}

uses
  CnWizDllEntry in 'Framework\CnWizDllEntry.pas',
  CnWizConsts in 'Framework\CnWizConsts.pas',
  CnWizCompilerConst in 'Framework\CnWizCompilerConst.pas',
  CnWizShortCut in 'Framework\CnWizShortCut.pas',
  CnWizMenuAction in 'Framework\CnWizMenuAction.pas',
  CnWizClasses in 'Framework\CnWizClasses.pas',
  CnWizManager in 'Framework\CnWizManager.pas',
  CnWizOptions in 'Framework\CnWizOptions.pas',
  CnWizSplash in 'Misc\CnWizSplash.pas',
  CnWizAbout in 'Misc\CnWizAbout.pas',
  CnWizCommentFrm in 'Misc\CnWizCommentFrm.pas' {CnWizCommentForm},
  CnWizBoot in 'Misc\CnWizBoot.pas' {CnWizBootForm},
  CnWizShareImages in 'Misc\CnWizShareImages.pas' {dmCnSharedImages: TDataModule},
  CnIDEVersion in 'Misc\CnIDEVersion.pas',
  CnWizMultiLang in 'MultiLang\CnWizMultiLang.pas' {CnTranslateForm},
  CnWizMultiLangFrame in 'MultiLang\CnWizMultiLangFrame.pas' {CnTranslateFrame: TFrame},
  CnIDETranslator in 'MultiLang\CnIDETranslator.pas',
  CnWizTranslate in 'MultiLang\CnWizTranslate.pas',
  CnWizUtils in 'Utils\CnWizUtils.pas',
  CnWizIdeUtils in 'Utils\CnWizIdeUtils.pas',
  CnWizCmdMsg in 'Command\CnWizCmdMsg.pas',
  CnWizCmdNotify in 'Command\CnWizCmdNotify.pas',
  CnWizCmdSend in 'Command\CnWizCmdSend.pas',
  CnWizConfigFrm in 'Config\CnWizConfigFrm.pas' {CnWizConfigForm},
  CnWizMenuSortFrm in 'Config\CnWizMenuSortFrm.pas' {CnMenuSortForm},
  CnWizSubActionShortCutFrm in 'Config\CnWizSubActionShortCutFrm.pas' {CnWizSubActionShortCutForm},
  CnWizIdeDock in 'Utils\CnWizIdeDock.pas' {CnIdeDockForm},
  CnImageProviderMgr in 'Utils\CnImageProviderMgr.pas',
  CnImageProviderIconFinder in 'Utils\CnImageProviderIconFinder.pas',
  CnImageProviderFindIcons in 'Utils\CnImageProviderFindIcons.pas',
  CnImageProviderIcons8 in 'Utils\CnImageProviderIcons8.pas',
  CnImageProviderLocalCache in 'Utils\CnImageProviderLocalCache.pas',
  CnDelphiCodeWizard in 'DelphiCode\CnDelphiCodeWizard.pas',
  CnDelphiCodeAI in 'DelphiCode\CnDelphiCodeAI.pas',
  CnDelphiCodeCLIConfig in 'DelphiCode\CnDelphiCodeCLIConfig.pas',
  CnDelphiCodeCLI in 'DelphiCode\CnDelphiCodeCLI.pas',
  CnDelphiCodeChatFrm in 'DelphiCode\CnDelphiCodeChatFrm.pas',
  CnDelphiCodeAboutFrm in 'DelphiCode\CnDelphiCodeAboutFrm.pas',
  CnDelphiCodeQuestionFrm in 'DelphiCode\CnDelphiCodeQuestionFrm.pas',
  CnDelphiCodeMCPLogger in 'DelphiCode\CnDelphiCodeMCPLogger.pas',
  CnDelphiCodeMCPTypes in 'DelphiCode\CnDelphiCodeMCPTypes.pas',
  CnDelphiCodeMCPHttp in 'DelphiCode\CnDelphiCodeMCPHttp.pas',
  CnDelphiCodeMCP in 'DelphiCode\CnDelphiCodeMCP.pas',
  CnDelphiCodeMCPTools in 'DelphiCode\CnDelphiCodeMCPTools.pas';

{$R *.RES}
{$R DelphiCode\delphicode.res}

begin
end.
