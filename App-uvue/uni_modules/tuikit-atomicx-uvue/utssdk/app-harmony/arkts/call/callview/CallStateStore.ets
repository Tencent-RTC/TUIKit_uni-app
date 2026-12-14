import { EngineBridge, SubscriptionToken } from '@tencentcloud/atomicxcore'

const TAG = '[UTS-Harmony-CallState]'
const CH_CALL_STATE: string = 'CallModule.stateChanged'
const CH_DEVICE_STATE: string = 'DeviceModule.stateChanged'
const CH_CAMERA_STATE: string = 'DeviceModule.onCameraStateChanged'
const CH_MICROPHONE_STATE: string = 'DeviceModule.onMicrophoneStateChanged'
const CH_FRONT_CAMERA: string = 'DeviceModule.onIsFrontCameraChanged'

export enum CallMediaKind {
  Audio = 1,
  Video = 2
}

export enum CallMemberStatus {
  None = 0,
  Waiting = 1,
  Accept = 2
}

export enum CallNetQuality {
  Unknown = 0,
  Excellent = 1,
  Good = 2,
  Poor = 3,
  Bad = 4,
  VeryBad = 5,
  Down = 6
}

export enum CallDeviceState {
  Off = 0,
  On = 1
}

export class CallSession {
  callId: string = ''
  roomId: string = ''
  inviterId: string = ''
  inviteeIds: string[] = []
  chatGroupId: string = ''
  mediaType: CallMediaKind = CallMediaKind.Audio
  startTime: number = 0
  duration: number = 0
}

export class CallMember {
  id: string = ''
  name: string = ''
  avatarURL: string = ''
  status: CallMemberStatus = CallMemberStatus.None
  isMicrophoneOpened: boolean = false
  isCameraOpened: boolean = false
}

export type CallObserver<T> = (value: T) => void
export type CallEquals<T> = (a: T, b: T) => boolean

export class CallObservable<T> {
  private current: T
  private equals: CallEquals<T>
  private observers: Map<number, CallObserver<T>> = new Map<number, CallObserver<T>>()
  private seq: number = 0

  constructor(value: T, equals: CallEquals<T>) {
    this.current = value
    this.equals = equals
  }

  get value(): T {
    return this.current
  }

  observe(handler: CallObserver<T>): number {
    this.seq = this.seq + 1
    const token = this.seq
    this.observers.set(token, handler)
    handler(this.current)
    return token
  }

  remove(token: number): void {
    this.observers.delete(token)
  }

  set(next: T): void {
    if (this.equals(this.current, next)) {
      return
    }
    this.current = next
    const handlers: CallObserver<T>[] = Array.from(this.observers.values())
    handlers.forEach((handler: CallObserver<T>): void => {
      handler(next)
    })
  }
}

function stringListEquals(a: string[], b: string[]): boolean {
  if (a.length !== b.length) {
    return false
  }
  for (let i = 0; i < a.length; i++) {
    if (a[i] !== b[i]) {
      return false
    }
  }
  return true
}

export function sessionEquals(a: CallSession, b: CallSession): boolean {
  return a.callId === b.callId && a.roomId === b.roomId && a.inviterId === b.inviterId
    && stringListEquals(a.inviteeIds, b.inviteeIds) && a.chatGroupId === b.chatGroupId
    && a.mediaType === b.mediaType && a.startTime === b.startTime && a.duration === b.duration
}

export function memberEquals(a: CallMember, b: CallMember): boolean {
  return a.id === b.id && a.name === b.name && a.avatarURL === b.avatarURL && a.status === b.status
    && a.isMicrophoneOpened === b.isMicrophoneOpened && a.isCameraOpened === b.isCameraOpened
}

function memberListEquals(a: CallMember[], b: CallMember[]): boolean {
  if (a.length !== b.length) {
    return false
  }
  for (let i = 0; i < a.length; i++) {
    if (!memberEquals(a[i], b[i])) {
      return false
    }
  }
  return true
}

function numberMapEquals(a: Map<string, number>, b: Map<string, number>): boolean {
  if (a.size !== b.size) {
    return false
  }
  let same = true
  a.forEach((value: number, key: string): void => {
    if (!b.has(key) || b.get(key) !== value) {
      same = false
    }
  })
  return same
}

function deviceStateEquals(a: CallDeviceState, b: CallDeviceState): boolean {
  return a === b
}

function boolEquals(a: boolean, b: boolean): boolean {
  return a === b
}

export function readText(value: Object | null | undefined): string {
  if (typeof value === 'string') {
    return value as string
  }
  if (typeof value === 'number') {
    return (value as number).toString()
  }
  return ''
}

export function readInt(value: Object | null | undefined): number {
  if (typeof value === 'number') {
    return Math.trunc(value as number)
  }
  if (typeof value === 'boolean') {
    return (value as boolean) ? 1 : 0
  }
  if (typeof value === 'string') {
    const parsed = Number.parseInt(value as string)
    return Number.isNaN(parsed) ? 0 : parsed
  }
  return 0
}

export function readBool(value: Object | null | undefined): boolean {
  if (typeof value === 'boolean') {
    return value as boolean
  }
  if (typeof value === 'number') {
    return (value as number) !== 0
  }
  return false
}

export function readRecord(value: Object | null | undefined): Record<string, Object> | null {
  if (value === null || value === undefined || typeof value !== 'object' || Array.isArray(value)) {
    return null
  }
  return value as Record<string, Object>
}

export function readList(value: Object | null | undefined): Object[] | null {
  if (value === null || value === undefined || !Array.isArray(value)) {
    return null
  }
  return value as Object[]
}

export function parseJsonRecord(text: string): Record<string, Object> | null {
  if (text.length === 0) {
    return null
  }
  try {
    return readRecord(JSON.parse(text) as Object)
  } catch (e) {
    console.error(`${TAG} parse json failed`, e)
    return null
  }
}

function parseCallInfo(raw: Record<string, Object>): CallSession {
  const session = new CallSession()
  const strRoomId = readText(raw['strRoomId'])
  session.callId = readText(raw['callId'])
  session.roomId = strRoomId.length > 0 ? strRoomId : readText(raw['roomId'])
  session.inviterId = readText(raw['inviter'])
  const invitees = readList(raw['inviteeList']) ?? []
  session.inviteeIds = invitees.map((item: Object): string => readText(item))
  session.chatGroupId = readText(raw['groupId'])
  session.mediaType = readInt(raw['mediaType']) === 2 ? CallMediaKind.Video : CallMediaKind.Audio
  session.startTime = readInt(raw['startTime'])
  session.duration = readInt(raw['duration'])
  return session
}

function parseMember(raw: Record<string, Object>): CallMember {
  const member = new CallMember()
  member.id = readText(raw['id'])
  member.name = readText(raw['name'])
  member.avatarURL = readText(raw['avatarUrl'])
  const status = readInt(raw['status'])
  member.status = status === 2 ? CallMemberStatus.Accept : (status === 1 ? CallMemberStatus.Waiting : CallMemberStatus.None)
  member.isMicrophoneOpened = readBool(raw['isMicrophoneOpened'])
  member.isCameraOpened = readBool(raw['isCameraOpened'])
  return member
}

function parseIntMap(raw: Record<string, Object>): Map<string, number> {
  const result = new Map<string, number>()
  Object.keys(raw).forEach((key: string): void => {
    result.set(key, readInt(raw[key]))
  })
  return result
}

export class CallStateStore {
  private static instance: CallStateStore | null = null

  readonly activeCall: CallObservable<CallSession> =
    new CallObservable<CallSession>(new CallSession(), sessionEquals)
  readonly selfInfo: CallObservable<CallMember> = new CallObservable<CallMember>(new CallMember(), memberEquals)
  readonly allParticipants: CallObservable<CallMember[]> =
    new CallObservable<CallMember[]>([], memberListEquals)
  readonly speakerVolumes: CallObservable<Map<string, number>> =
    new CallObservable<Map<string, number>>(new Map<string, number>(), numberMapEquals)
  readonly networkQualities: CallObservable<Map<string, number>> =
    new CallObservable<Map<string, number>>(new Map<string, number>(), numberMapEquals)
  readonly cameraStatus: CallObservable<CallDeviceState> =
    new CallObservable<CallDeviceState>(CallDeviceState.Off, deviceStateEquals)
  readonly microphoneStatus: CallObservable<CallDeviceState> =
    new CallObservable<CallDeviceState>(CallDeviceState.Off, deviceStateEquals)
  readonly isFrontCamera: CallObservable<boolean> = new CallObservable<boolean>(true, boolEquals)

  private tokens: SubscriptionToken[] = []

  static shared(): CallStateStore {
    if (CallStateStore.instance === null) {
      const created = new CallStateStore()
      CallStateStore.instance = created
      created.install()
    }
    return CallStateStore.instance as CallStateStore
  }

  private install(): void {
    this.tokens.push(EngineBridge.subscribe(CH_CALL_STATE, (_id: string, jsonData: string): void => {
      this.handleCallStateChanged(jsonData ?? '')
    }))
    this.tokens.push(EngineBridge.subscribe(CH_DEVICE_STATE, (_id: string, jsonData: string): void => {
      this.handleDeviceStateChanged(jsonData ?? '')
    }))
    this.tokens.push(EngineBridge.subscribe(CH_CAMERA_STATE, (_id: string, jsonData: string): void => {
      const payload = parseJsonRecord(jsonData ?? '')
      if (payload !== null && typeof payload['isOpen'] === 'boolean') {
        this.cameraStatus.set(readBool(payload['isOpen']) ? CallDeviceState.On : CallDeviceState.Off)
      }
    }))
    this.tokens.push(EngineBridge.subscribe(CH_MICROPHONE_STATE, (_id: string, jsonData: string): void => {
      const payload = parseJsonRecord(jsonData ?? '')
      if (payload !== null && typeof payload['isOpen'] === 'boolean') {
        this.microphoneStatus.set(readBool(payload['isOpen']) ? CallDeviceState.On : CallDeviceState.Off)
      }
    }))
    this.tokens.push(EngineBridge.subscribe(CH_FRONT_CAMERA, (_id: string, jsonData: string): void => {
      const payload = parseJsonRecord(jsonData ?? '')
      if (payload !== null && typeof payload['isFront'] === 'boolean') {
        this.isFrontCamera.set(readBool(payload['isFront']))
      }
    }))
    console.log(`${TAG} installed`)
  }

  private handleCallStateChanged(jsonData: string): void {
    const payload = parseJsonRecord(jsonData)
    if (payload === null) {
      return
    }
    const callInfo = readRecord(payload['callInfo'])
    if (callInfo !== null) {
      this.activeCall.set(parseCallInfo(callInfo))
    }
    const selfRaw = readRecord(payload['selfInfo'])
    if (selfRaw !== null) {
      this.selfInfo.set(parseMember(selfRaw))
    }
    const list = readList(payload['allParticipants'])
    if (list !== null) {
      const members: CallMember[] = []
      list.forEach((item: Object): void => {
        const raw = readRecord(item)
        if (raw !== null) {
          members.push(parseMember(raw))
        }
      })
      this.allParticipants.set(members)
    }
    const volumes = readRecord(payload['speakerVolumes'])
    if (volumes !== null) {
      this.speakerVolumes.set(parseIntMap(volumes))
    }
    const qualities = readRecord(payload['networkQualities'])
    if (qualities !== null) {
      this.networkQualities.set(parseIntMap(qualities))
    }
  }

  private handleDeviceStateChanged(jsonData: string): void {
    const payload = parseJsonRecord(jsonData)
    if (payload === null) {
      return
    }
    const property = readText(payload['property'])
    if (property === 'cameraStatus') {
      this.cameraStatus.set(readInt(payload['cameraStatus']) === 1 ? CallDeviceState.On : CallDeviceState.Off)
    } else if (property === 'microphoneStatus') {
      this.microphoneStatus.set(readInt(payload['microphoneStatus']) === 1 ? CallDeviceState.On : CallDeviceState.Off)
    } else if (property === 'isFrontCamera' && typeof payload['isFrontCamera'] === 'boolean') {
      this.isFrontCamera.set(readBool(payload['isFrontCamera']))
    }
  }
}
