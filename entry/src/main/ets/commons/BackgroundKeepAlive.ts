import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0xF1C3;
const TAG: string = 'ClashHM-KeepAlive';

/**
 * 后台长时任务（M2 仅实现 dataTransfer 一档）。
 * M4 再补齐三级回落：
 *   1) specialScenarioProcessing（需 ohos.permission.KEEP_BACKGROUND_RUNNING_SPECIAL_SCENARIO）
 *   2) taskKeeping + RunningLock（PC / 2in1）
 *   3) dataTransfer 实况窗（当前实现，手机 / 平板回落档）
 */
export class BackgroundKeepAlive {
  private static taskId: number = -1;

  static isRunning(): boolean {
    return BackgroundKeepAlive.taskId >= 0;
  }

  static async start(context: common.UIAbilityContext, bundleName: string,
    abilityName: string): Promise<void> {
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

    const request: backgroundTaskManager.ContinuousTaskRequest =
      new backgroundTaskManager.ContinuousTaskRequest();
    request.backgroundTaskModes = [backgroundTaskManager.BackgroundTaskMode.MODE_DATA_TRANSFER];
    request.backgroundTaskSubmodes = [backgroundTaskManager.BackgroundTaskSubmode.SUBMODE_LIVE_VIEW_NOTIFICATION];
    request.wantAgent = agent;

    const task: backgroundTaskManager.ContinuousTaskNotification =
      await backgroundTaskManager.startBackgroundRunning(context, request);
    BackgroundKeepAlive.taskId = task.continuousTaskId ?? -1;
    hilog.info(DOMAIN, TAG, 'started continuous task id=%{public}d', BackgroundKeepAlive.taskId);
  }

  static async stop(context: common.UIAbilityContext): Promise<void> {
    if (BackgroundKeepAlive.taskId < 0) {
      return;
    }
    const id: number = BackgroundKeepAlive.taskId;
    BackgroundKeepAlive.taskId = -1;
    try {
      await backgroundTaskManager.stopBackgroundRunning(context, id);
      hilog.info(DOMAIN, TAG, 'stopped continuous task id=%{public}d', id);
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      hilog.warn(DOMAIN, TAG, 'stopBackgroundRunning failed: %{public}s', e.message ?? String(err));
    }
  }
}
