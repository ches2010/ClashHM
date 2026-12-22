@Entry
@Component
struct WidgetCard {
  @LocalStorageProp('statusText') statusText: string = '未连接';
  @LocalStorageProp('hintText') hintText: string = '点击打开 ClashHM';

  build() {
    Column({ space: 4 }) {
      Text('ClashHM')
        .fontSize(13)
        .fontWeight(FontWeight.Bold)
        .fontColor('#1F3864')
      Text(this.statusText)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
      Text(this.hintText)
        .fontSize(10)
        .opacity(0.6)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick((): void => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { from: 'widget' }
      });
    })
  }
}
