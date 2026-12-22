import { abilityAccessCtrl, bundleManager, common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { BusinessError, runningLock } from '@kit.BasicServicesKit';
import { DiagLog } from './DiagLog';

const RUNNING_LOCK_NAME: string = 'ClashHmVpnKeepAlive';
const RUNNING_LOCK_HOLD_MS: number = 5 * 60 * 1000;
const CONSENT_TIMEOUT_MS: number = 30 * 1000;

export type KeepAliveMode = 'none' | 'specialScenario' | 'taskKeeping' | 'dataTransfer';

/**
 * 后台长时任务，三级回落（M4）：
 *   1) specialScenarioProcessing —— 需 ohos.permission.KEEP_BACKGROUND_RUNNING_SPECIAL_SCENARIO 且用户授权
 *   2) taskKeeping + RunningLock —— PC / 2in1 或无特殊权限时
 *   3) dataTransfer（实况窗通知）—— 最后回落
 * 实际用哪一档写进 DiagLog：KEEP mode=...
 */
export class BackgroundKeepAlive {
  private static taskId: number = -1;
  private static mode: KeepAliveMode = 'none';
  private static lock: runningLock.RunningLock | null = null;
  private static notificationId: number = -1;
  private static progressTimer: number = -1;
  private static progressTick: number = 0;

  static isRunning(): boolean {
    return BackgroundKeepAlive.taskId >= 0;
  }

  static currentMode(): KeepAliveMode {
    return BackgroundKeepAlive.mode;
  }

  private static async hasSpecialScenarioPermission(): Promise<boolean> {
    try {
      const info: bundleManager.BundleInfo = await bundleManager.getBundleInfoForSelf(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const tokenId: number = info.appInfo.accessTokenId;
      const status: abilityAccessCtrl.GrantStatus = await abilityAccessCtrl.createAtManager().checkAccessToken(
        tokenId, 'ohos.permission.KEEP_BACKGROUND_RUNNING_SPECIAL_SCENARIO');
      return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (_e) {
      return false;
    }
  }

  private static authGranted(auth: backgroundTaskManager.UserAuthResult): boolean {
    const once: backgroundTaskManager.UserAuthResult =
      backgroundTaskManager.UserAuthResult?.GRANTED_ONCE ?? (3 as backgroundTaskManager.UserAuthResult);
    const always: backgroundTaskManager.UserAuthResult =
      backgroundTaskManager.UserAuthResult?.GRANTED_ALWAYS ?? (4 as backgroundTaskManager.UserAuthResult);
    return auth === once || auth === always;
  }

  private static async checkAuth(ctx: common.UIAbilityContext,
    request: backgroundTaskManager.ContinuousTaskRequest): Promise<backgroundTaskManager.UserAuthResult> {
    const notDetermined: backgroundTaskManager.UserAuthResult =
      backgroundTaskManager.UserAuthResult?.NOT_DETERMINED ?? (1 as backgroundTaskManager.UserAuthResult);
    try {
      if (typeof request.checkSpecialScenarioAuthResult === 'function') {
        return await request.checkSpecialScenarioAuthResult(ctx);
      }
      if (typeof request.checkSpecialScenarioAuth === 'function') {
        return await request.checkSpecialScenarioAuth(ctx);
      }
    } catch (_e) {
    }
    return notDetermined;
  }

  private static requestConsent(ctx: common.UIAbilityContext,
    request: backgroundTaskManager.ContinuousTaskRequest): Promise<backgroundTaskManager.UserAuthResult> {
    const notDetermined: backgroundTaskManager.UserAuthResult =
      backgroundTaskManager.UserAuthResult?.NOT_DETERMINED ?? (1 as backgroundTaskManager.UserAuthResult);
    return new Promise<backgroundTaskManager.UserAuthResult>(
      (resolve: (r: backgroundTaskManager.UserAuthResult) => void): void => {
        let done: boolean = false;
        const finish = (r: backgroundTaskManager.UserAuthResult): void => {
          if (!done) {
            done = true;
            resolve(r);
          }
        };
        const timer: number = setTimeout((): void => {
          finish(notDetermined);
        }, CONSENT_TIMEOUT_MS);
        try {
          if (typeof request.requestAuthFromUserByDialog === 'function') {
            request.requestAuthFromUserByDialog(ctx, (r: backgroundTaskManager.UserAuthResult): void => {
              clearTimeout(timer);
              finish(r);
            });
          } else if (typeof request.requestAuthFromUser === 'function') {
            request.requestAuthFromUser(ctx, (r: backgroundTaskManager.UserAuthResult): void => {
              clearTimeout(timer);
              finish(r);
            });
          } else {
            clearTimeout(timer);
            finish(notDetermined);
          }
        } catch (_e) {
          clearTimeout(timer);
          finish(notDetermined);
        }
      });
  }

  private static async trySpecialScenario(ctx: common.UIAbilityContext,
    agent: WantAgent): Promise<backgroundTaskManager.ContinuousTaskNotification | null> {
    const specialMode: backgroundTaskManager.BackgroundTaskMode | undefined =
      backgroundTaskManager.BackgroundTaskMode?.MODE_SPECIAL_SCENARIO_PROCESSING;
    const specialSubmode: backgroundTaskManager.BackgroundTaskSubmode | undefined =
      backgroundTaskManager.BackgroundTaskSubmode?.SUBMODE_MEDIA_PROCESS_NORMAL_NOTIFICATION;
    if (specialMode === undefined || specialSubmode === undefined) {
      return null;
    }
    if (!await BackgroundKeepAlive.hasSpecialScenarioPermission()) {
      DiagLog.info('KEEP', 'specialScenario: no permission, fallback');
      return null;
    }
    const request: backgroundTaskManager.ContinuousTaskRequest = new backgroundTaskManager.ContinuousTaskRequest();
    request.backgroundTaskModes = [specialMode];
    request.backgroundTaskSubmodes = [specialSubmode];
    request.wantAgent = agent;
    if (typeof request.isModeSupported === 'function') {
      let supported: boolean = false;
      try {
        supported = request.isModeSupported();
      } catch (_e) {
        supported = false;
      }
      if (!supported) {
        DiagLog.info('KEEP', 'specialScenario: unsupported on device, fallback');
        return null;
      }
    }
    let auth: backgroundTaskManager.UserAuthResult = await BackgroundKeepAlive.checkAuth(ctx, request);
    if (!BackgroundKeepAlive.authGranted(auth)) {
      auth = await BackgroundKeepAlive.requestConsent(ctx, request);
    }
    if (!BackgroundKeepAlive.authGranted(auth)) {
      DiagLog.info('KEEP', 'specialScenario: auth not granted, fallback');
      return null;
    }
    try {
      return await backgroundTaskManager.startBackgroundRunning(ctx, request);
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      DiagLog.warn('KEEP', 'specialScenario start failed: ' + (e.message ?? String(err)));
      return null;
    }
  }

  private static async tryTaskKeeping(ctx: common.UIAbilityContext,
    agent: WantAgent): Promise<backgroundTaskManager.ContinuousTaskNotification | null> {
    const keepMode: backgroundTaskManager.BackgroundTaskMode | undefined =
      backgroundTaskManager.BackgroundTaskMode?.MODE_TASK_KEEPING;
    const normalSubmode: backgroundTaskManager.BackgroundTaskSubmode | undefined =
      backgroundTaskManager.BackgroundTaskSubmode?.SUBMODE_NORMAL_NOTIFICATION;
    if (keepMode === undefined || normalSubmode === undefined) {
      return null;
    }
    const request: backgroundTaskManager.ContinuousTaskRequest = new backgroundTaskManager.ContinuousTaskRequest();
    request.backgroundTaskModes = [keepMode];
    request.backgroundTaskSubmodes = [normalSubmode];
    request.wantAgent = agent;
    if (typeof request.isModeSupported === 'function') {
      let supported: boolean = false;
      try {
        supported = request.isModeSupported();
      } catch (_e) {
        supported = false;
      }
      if (!supported) {
        return null;
      }
    }
    try {
      const task: backgroundTaskManager.ContinuousTaskNotification =
        await backgroundTaskManager.startBackgroundRunning(ctx, request);
      await BackgroundKeepAlive.acquireLock();
      return task;
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      DiagLog.info('KEEP', 'taskKeeping unavailable: ' + (e.message ?? String(err)));
      return null;
    }
  }

  private static async acquireLock(): Promise<void> {
    if (typeof runningLock?.create !== 'function') {
      return;
    }
    const lockType: runningLock.RunningLockType =
      runningLock.RunningLockType?.BACKGROUND_USER_IDLE ?? (129 as runningLock.RunningLockType);
    try {
      if (typeof runningLock.isSupported === 'function' && !runningLock.isSupported(lockType)) {
        return;
      }
      if (BackgroundKeepAlive.lock === null) {
        BackgroundKeepAlive.lock = await runningLock.create(RUNNING_LOCK_NAME, lockType);
      }
      BackgroundKeepAlive.lock.hold(RUNNING_LOCK_HOLD_MS);
      DiagLog.info('KEEP', 'runningLock held');
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      DiagLog.warn('KEEP', 'runningLock failed: ' + (e.message ?? String(err)));
    }
  }

  private static releaseLock(): void {
    const lock: runningLock.RunningLock | null = BackgroundKeepAlive.lock;
    BackgroundKeepAlive.lock = null;
    if (lock === null) {
      return;
    }
    try {
      if (typeof lock.isHolding !== 'function' || lock.isHolding()) {
        lock.unhold();
      }
    } catch (_e) {
    }
  }

  /** dataTransfer（实况窗）档：周期性刷新实况窗进度，保持任务活跃 */
  private static startProgressUpdates(notificationId: number): void {
    BackgroundKeepAlive.notificationId = notificationId;
    BackgroundKeepAlive.progressTick = 0;
    if (BackgroundKeepAlive.progressTimer >= 0) {
      clearInterval(BackgroundKeepAlive.progressTimer);
    }
    BackgroundKeepAlive.progressTimer = setInterval((): void => {
      BackgroundKeepAlive.publishLiveView();
    }, 30000);
    BackgroundKeepAlive.publishLiveView();
  }

  private static stopProgressUpdates(): void {
    if (BackgroundKeepAlive.progressTimer >= 0) {
      clearInterval(BackgroundKeepAlive.progressTimer);
      BackgroundKeepAlive.progressTimer = -1;
    }
    const id: number = BackgroundKeepAlive.notificationId;
    BackgroundKeepAlive.notificationId = -1;
    if (id >= 0) {
      try {
        notificationManager.cancel(id);
      } catch (_e) {
      }
    }
  }

  private static async publishLiveView(): Promise<void> {
    const id: number = BackgroundKeepAlive.notificationId;
    if (id < 0) {
      return;
    }
    BackgroundKeepAlive.progressTick = (BackgroundKeepAlive.progressTick + 1) % 98;
    const value: number = BackgroundKeepAlive.progressTick + 1;
    try {
      await notificationManager.publish({
        id: id,
        notificationSlotType: notificationManager.SlotType.LIVE_VIEW,
        isAlertOnce: true,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_SYSTEM_LIVE_VIEW,
          systemLiveView: {
            typeCode: 8,
            title: 'ClashHM VPN',
            text: '代理运行中',
            progress: { currentValue: value, isPercentage: true }
          }
        },
        template: {
          name: 'downloadTemplate',
          data: { title: 'ClashHM VPN', fileName: '代理运行中', progressValue: value }
        }
      });
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      DiagLog.warn('KEEP', 'liveview publish failed: ' + (e.message ?? String(err)));
    }
  }

  static async start(context: common.UIAbilityContext, bundleName: string, abilityName: string): Promise<void> {
    if (BackgroundKeepAlive.taskId >= 0) {
      return;
    }
    const info: wantAgent.WantAgentInfo = {
      wants: [{ bundleName: bundleName, abilityName: abilityName }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 0,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    };
    const agent: WantAgent = await wantAgent.getWantAgent(info);

    let task: backgroundTaskManager.ContinuousTaskNotification | null = null;
    let mode: KeepAliveMode = 'dataTransfer';

    task = await BackgroundKeepAlive.trySpecialScenario(context, agent);
    if (task !== null) {
      mode = 'specialScenario';
    }
    if (task === null) {
      task = await BackgroundKeepAlive.tryTaskKeeping(context, agent);
      if (task !== null) {
        mode = 'taskKeeping';
      }
    }
    if (task === null) {
      const request: backgroundTaskManager.ContinuousTaskRequest = new backgroundTaskManager.ContinuousTaskRequest();
      request.backgroundTaskModes = [backgroundTaskManager.BackgroundTaskMode.MODE_DATA_TRANSFER];
      request.backgroundTaskSubmodes = [backgroundTaskManager.BackgroundTaskSubmode.SUBMODE_LIVE_VIEW_NOTIFICATION];
      request.wantAgent = agent;
      task = await backgroundTaskManager.startBackgroundRunning(context, request);
      mode = 'dataTransfer';
    }

    BackgroundKeepAlive.taskId = task.continuousTaskId ?? -1;
    BackgroundKeepAlive.mode = mode;
    if (mode === 'dataTransfer') {
      BackgroundKeepAlive.startProgressUpdates(task.notificationId ?? -1);
    }
    DiagLog.info('KEEP', `started mode=${mode} taskId=${BackgroundKeepAlive.taskId}`);
  }

  static async stop(context: common.UIAbilityContext): Promise<void> {
    BackgroundKeepAlive.stopProgressUpdates();
    BackgroundKeepAlive.releaseLock();
    const id: number = BackgroundKeepAlive.taskId;
    BackgroundKeepAlive.taskId = -1;
    BackgroundKeepAlive.mode = 'none';
    if (id < 0) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(context, id);
      DiagLog.info('KEEP', 'stopped taskId=' + id);
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      DiagLog.warn('KEEP', 'stopBackgroundRunning failed: ' + (e.message ?? String(err)));
    }
  }
}
