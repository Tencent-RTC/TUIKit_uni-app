// 鸿蒙不支持三方应用的 SYSTEM_FLOAT_WINDOW（system_basic 级），悬浮窗走系统画中画。
// 与 android 端 FloatViewManager 语义对齐：进入失败回 -1，用户主动关闭画中画则结束通话。

import { common } from '@kit.AbilityKit'
import { PiPWindow } from '@kit.ArkUI'
import { EngineBridge } from '@tencentcloud/atomicxcore'

const TAG = '[UTS-Harmony-CallPip]'
const API_HANGUP: string = 'CallModule.hangup'
const PIP_WIDTH: number = 360
const PIP_HEIGHT: number = 640
const PIP_START_TIMEOUT_MS: number = 3000

export const PIP_CODE_OK: number = 0
export const PIP_CODE_FAILED: number = -1
export const PIP_CODE_DISABLED: number = -2
export const PIP_CODE_UNSUPPORTED: number = -3

export class CallPipResult {
  readonly code: number
  readonly message: string

  constructor(code: number, message: string) {
    this.code = code
    this.message = message
  }
}

enum PipPhase {
  idle,
  preparing,
  starting,
  started,
}

export class CallPipManager {
  private static instance: CallPipManager = new CallPipManager()
  private controller: PiPWindow.PiPController | null = null
  private placeholder: XComponentController = new XComponentController()
  private phase: PipPhase = PipPhase.idle
  private generation: number = 0
  private startWaiter: ((shown: boolean) => void) | null = null

  static shared(): CallPipManager {
    return CallPipManager.instance
  }

  isSupported(): boolean {
    try {
      return canIUse('SystemCapability.Window.SessionManager')
    } catch (e) {
      console.error(`${TAG} canIUse failed`, e)
      return false
    }
  }

  async enter(context: common.UIAbilityContext,
    componentController: XComponentController | null): Promise<CallPipResult> {
    if (!this.isSupported()) {
      console.warn(`${TAG} PiP unsupported on this device`)
      return new CallPipResult(PIP_CODE_UNSUPPORTED, 'pip capability unsupported')
    }
    if (!PiPWindow.isPiPEnabled()) {
      console.warn(`${TAG} PiP disabled in system settings`)
      return new CallPipResult(PIP_CODE_DISABLED, 'pip disabled in system settings')
    }
    if (this.phase === PipPhase.started && this.controller !== null) {
      console.log(`${TAG} PiP already shown, reuse it`)
      return new CallPipResult(PIP_CODE_OK, 'pip already shown')
    }
    if (this.phase !== PipPhase.idle) {
      console.warn(`${TAG} PiP is busy, phase=${this.phase}`)
      return new CallPipResult(PIP_CODE_FAILED, 'pip busy')
    }

    const generation = ++this.generation
    this.phase = PipPhase.preparing
    const target = componentController !== null ? componentController : this.placeholder
    const config: PiPWindow.PiPConfiguration = {
      context: context,
      componentController: target,
      templateType: PiPWindow.PiPTemplateType.VIDEO_CALL,
      controlGroups: new Array<PiPWindow.PiPControlGroup>(),
      contentWidth: PIP_WIDTH,
      contentHeight: PIP_HEIGHT,
    }

    let created: PiPWindow.PiPController
    try {
      created = await PiPWindow.create(config)
    } catch (e) {
      this.phase = PipPhase.idle
      console.error(`${TAG} PiPWindow.create failed`, e)
      return new CallPipResult(PIP_CODE_FAILED, 'pip create failed')
    }
    if (generation !== this.generation) {
      await this.stop(created)
      return new CallPipResult(PIP_CODE_FAILED, 'pip start cancelled')
    }

    created.on('stateChange', (state: PiPWindow.PiPState, reason: string): void => {
      this.handleStateChanged(generation, state, reason)
    })
    created.setAutoStartEnabled(false)
    created.setPiPControlEnabled(PiPWindow.PiPControlType.VIDEO_PLAY_PAUSE, false)
    created.setPiPControlEnabled(PiPWindow.PiPControlType.MUTE_SWITCH, false)
    this.controller = created
    this.phase = PipPhase.starting

    const shown = this.waitStarted(generation)
    try {
      await created.startPiP()
      console.log(`${TAG} startPiP resolved, videoBound=${componentController !== null}`)
    } catch (e) {
      this.settleStart(false)
      await this.disposeCurrent()
      console.error(`${TAG} startPiP failed`, e)
      return new CallPipResult(PIP_CODE_FAILED, 'pip start failed')
    }

    if (!await shown || generation !== this.generation || this.controller !== created) {
      await this.disposeCurrent()
      console.warn(`${TAG} PiP did not reach STARTED`)
      return new CallPipResult(PIP_CODE_FAILED, 'pip start timeout')
    }
    this.phase = PipPhase.started
    return new CallPipResult(PIP_CODE_OK, 'pip started')
  }

  async exit(): Promise<void> {
    this.generation++
    const pip = this.controller
    this.releaseController()
    this.settleStart(false)
    if (pip !== null) {
      await this.stop(pip)
    }
  }

  async destroy(): Promise<void> {
    await this.exit()
    this.controller = null
  }

  private waitStarted(generation: number): Promise<boolean> {
    return new Promise<boolean>((resolve: (shown: boolean) => void): void => {
      this.startWaiter = (shown: boolean): void => {
        resolve(shown)
      }
      setTimeout((): void => {
        if (generation !== this.generation || this.startWaiter === null) return
        this.settleStart(false)
      }, PIP_START_TIMEOUT_MS)
    })
  }

  private settleStart(shown: boolean): void {
    const waiter = this.startWaiter
    this.startWaiter = null
    if (waiter !== null) {
      waiter(shown)
    }
  }

  private releaseController(): void {
    const pip = this.controller
    this.controller = null
    this.phase = PipPhase.idle
    if (pip !== null) {
      pip.off('stateChange')
    }
  }

  private async disposeCurrent(): Promise<void> {
    const pip = this.controller
    this.releaseController()
    this.settleStart(false)
    if (pip !== null) {
      await this.stop(pip)
    }
  }

  private async stop(pip: PiPWindow.PiPController): Promise<void> {
    try {
      await pip.stopPiP()
    } catch (e) {
      console.warn(`${TAG} stopPiP failed`, e)
    }
  }

  private handleStateChanged(generation: number, state: PiPWindow.PiPState, reason: string): void {
    if (generation !== this.generation) return
    if (state === PiPWindow.PiPState.STARTED) {
      this.settleStart(true)
      return
    }
    if (state === PiPWindow.PiPState.ABOUT_TO_RESTORE) {
      console.log(`${TAG} PiP restore requested`)
      this.settleStart(false)
      this.releaseController()
      return
    }
    if (state === PiPWindow.PiPState.STOPPED || state === PiPWindow.PiPState.ERROR) {
      const userClosed = this.phase === PipPhase.started
      console.log(`${TAG} state=${state} reason=${reason} userClosed=${userClosed}`)
      this.settleStart(false)
      this.releaseController()
      if (userClosed) {
        this.hangupFromPip()
      }
    }
  }

  private hangupFromPip(): void {
    console.log(`${TAG} PiP closed by user, hangup`)
    EngineBridge.call(API_HANGUP, '{}', '').catch((err: object | null): void => {
      console.error(`${TAG} hangup from PiP failed`, JSON.stringify(err))
    })
  }
}
