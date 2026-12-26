@Entry
@Component
struct WidgetCard {
  @LocalStorageProp('statusText') statusText: string = '未连接';
  @LocalStorageProp('hintText') hintText: string = '点击打开 ClashHM';

  build() {
    Column({ space: 4 }) {
      Text('ClashHM')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#5cf2a8')
      Text(this.statusText)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#e5ede7')
      Text(this.hintText)
        .fontSize(10)
        .fontColor('#7c8b86')
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#11161d')
    .onClick((): void => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { from: 'widget' }
      });
    })
  }
}
