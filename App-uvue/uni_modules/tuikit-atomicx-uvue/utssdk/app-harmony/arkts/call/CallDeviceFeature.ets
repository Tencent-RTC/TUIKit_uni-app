import media from '@ohos.multimedia.media'
import audio from '@ohos.multimedia.audio'
import fs from '@ohos.file.fs'
import vibrator from '@ohos.vibrator'

const TAG = '[UTS-Harmony-CallDevice]'
const VIBRATE_INTERVAL_MS: number = 1500
const VIBRATE_DURATION_MS: number = 1000
const HTTP_PREFIX: string = 'http://'
const HTTPS_PREFIX: string = 'https://'

export class CallDeviceFeature {
  private static instance: CallDeviceFeature = new CallDeviceFeature()
  private player: media.AVPlayer | null = null
  private openedFd: number = -1
  private playToken: number = 0
  private vibrateTimer: number = -1
  private vibrating: boolean = false

  static shared(): CallDeviceFeature {
    return CallDeviceFeature.instance
  }

  playRingtone(path: string, loop: boolean): void {
    this.releasePlayer()
    if (path.length === 0) {
      return
    }
    const token: number = this.playToken
    media.createAVPlayer().then((player: media.AVPlayer): void => {
      if (token !== this.playToken || this.player !== null) {
        player.release().catch((): void => {})
        return
      }
      this.player = player
      player.on('stateChange', (state: media.AVPlayerState): void => {
        if (state === 'initialized') {
          player.audioRendererInfo = {
            usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
            rendererFlags: 0
          } as audio.AudioRendererInfo
          player.prepare().catch((err: object): void => {
            console.error(`${TAG} prepare rejected`, JSON.stringify(err))
          })
        } else if (state === 'prepared') {
          player.loop = loop
          player.play().catch((err: object): void => {
            console.error(`${TAG} play rejected`, JSON.stringify(err))
          })
        } else if (state === 'error') {
          this.releasePlayer()
        }
      })
      player.on('error', (): void => {
        this.releasePlayer()
      })
      this.applySource(player, path, token)
    }).catch((err: object): void => {
      console.error(`${TAG} createAVPlayer rejected`, JSON.stringify(err))
    })
  }

  stopRingtone(): void {
    this.releasePlayer()
  }

  startVibrating(): void {
    if (this.vibrating) {
      return
    }
    this.vibrating = true
    this.fireVibration()
    this.vibrateTimer = setInterval((): void => {
      this.fireVibration()
    }, VIBRATE_INTERVAL_MS)
  }

  stopVibrating(): void {
    this.vibrating = false
    if (this.vibrateTimer >= 0) {
      clearInterval(this.vibrateTimer)
      this.vibrateTimer = -1
    }
    try {
      vibrator.stopVibration()
    } catch (e) {
      console.warn(`${TAG} stopVibration failed`, e)
    }
  }

  private fireVibration(): void {
    try {
      vibrator.startVibration({
        type: 'time',
        duration: VIBRATE_DURATION_MS
      }, {
        usage: 'unknown'
      }).catch((err: object): void => {
        console.warn(`${TAG} startVibration rejected`, JSON.stringify(err))
      })
    } catch (e) {
      console.warn(`${TAG} startVibration failed`, e)
    }
  }

  private applySource(player: media.AVPlayer, path: string, token: number): void {
    if (path.startsWith(HTTP_PREFIX) || path.startsWith(HTTPS_PREFIX)) {
      player.url = path
      return
    }
    fs.open(path, fs.OpenMode.READ_ONLY).then((file: fs.File): void => {
      if (token !== this.playToken) {
        try {
          fs.closeSync(file.fd)
        } catch (e) {
          console.warn(`${TAG} close stale fd failed`, e)
        }
        return
      }
      this.openedFd = file.fd
      player.url = `fd://${file.fd}`
    }).catch((err: object): void => {
      console.error(`${TAG} open ringtone failed path=${path}`, JSON.stringify(err))
      this.releasePlayer()
    })
  }

  private releasePlayer(): void {
    this.playToken = this.playToken + 1
    const player: media.AVPlayer | null = this.player
    this.player = null
    if (player !== null) {
      player.release().catch((err: object): void => {
        console.warn(`${TAG} release rejected`, JSON.stringify(err))
      })
    }
    if (this.openedFd >= 0) {
      try {
        fs.closeSync(this.openedFd)
      } catch (e) {
        console.warn(`${TAG} close fd failed`, e)
      }
      this.openedFd = -1
    }
  }
}
