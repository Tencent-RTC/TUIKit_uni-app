/**
 * 鸿蒙长时任务（ContinuousTask）——对应 Android 的 Video/AudioForegroundService。
 *
 * 切到后台后系统会冻结或结束进程，会议中的采集、屏幕共享、音视频播放都会停。
 * 申请 audioRecording + audioPlayback 两种长时模式，让进程在后台继续运行，
 * 并在通知栏挂一个 WantAgent，点击拉回 EntryAbility。
 *
 * 权限 ohos.permission.KEEP_BACKGROUND_RUNNING 与 backgroundModes
 * 由 app 的 harmony-configs/entry/src/main/module.json5 声明。
 */

import { backgroundTaskManager } from '@kit.BackgroundTasksKit'
import { common, wantAgent, WantAgent } from '@kit.AbilityKit'
import { BusinessError } from '@kit.BasicServicesKit'

const TAG = '[ContinuousTask]'
const BG_MODES: string[] = ['audioRecording', 'audioPlayback']

let isRunning = false

export function startContinuousTask(context: common.Context): void {
  if (isRunning) return
  const uiContext = context as common.UIAbilityContext
  const info: wantAgent.WantAgentInfo = {
    wants: [{
      bundleName: uiContext.abilityInfo.bundleName,
      abilityName: uiContext.abilityInfo.name,
    }],
    actionType: wantAgent.OperationType.START_ABILITY,
    requestCode: 0,
    actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG],
  }
  wantAgent.getWantAgent(info).then((agent: WantAgent): void => {
    backgroundTaskManager.startBackgroundRunning(context, BG_MODES, agent)
      .then((): void => {
        isRunning = true
        console.info(`${TAG} started, modes=${BG_MODES.join(',')}`)
      })
      .catch((e: BusinessError): void => {
        console.error(`${TAG} start failed: code=${e.code}, message=${e.message}`)
      })
  }).catch((e: BusinessError): void => {
    console.error(`${TAG} getWantAgent failed: code=${e.code}, message=${e.message}`)
  })
}

export function stopContinuousTask(context: common.Context): void {
  if (!isRunning) return
  isRunning = false
  backgroundTaskManager.stopBackgroundRunning(context)
    .then((): void => {
      console.info(`${TAG} stopped`)
    })
    .catch((e: BusinessError): void => {
      console.error(`${TAG} stop failed: code=${e.code}, message=${e.message}`)
    })
}
