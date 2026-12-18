@Component
export default struct PrivacyUnlock {
  @Prop biometricReady: boolean = false;
  @Prop retry: boolean = false;
  @Prop credentialKnown: boolean = false;
  @Prop configured: boolean = false;
  @Prop credentialError: string = '';
  onRetry: () => void = () => {};
  onPassword: () => void = () => {};
  onRefresh: () => void = () => {};
  @State private showAction: boolean = false;
  @State private showBackdrop: boolean = false;
  private actionTimer: number = -1;

  aboutToDisappear(): void {
    clearTimeout(this.actionTimer);
  }

  private hint(): string {
    if (this.credentialError) return this.credentialError;
    if (this.biometricReady) {
      return this.retry ? '点击重新验证人脸或指纹' : '请验证人脸或指纹，打开隐私文件夹';
    }
    if (!this.credentialKnown) return '正在读取隐私凭据…';
    return this.configured ? '请验证隐私密码，打开隐私文件夹' : '请设置六位隐私密码';
  }

  private actionLabel(): string {
    if (this.credentialError) return '重新读取';
    if (!this.biometricReady && !this.configured) return '设置密码';
    return '使用密码';
  }

  build() {
    Stack() {
      Image($r('app.media.privacy_lock_backdrop'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Fill)
        .draggable(false)
        .opacity(this.showBackdrop ? 1 : 0)
        .animation({ delay: 450, duration: 850, curve: Curve.EaseInOut })

      Column() {
        Column({ space: 12 }) {
          Image($r('app.media.privacy_lock_shield'))
            .width(68)
            .height(68)
            .draggable(false)
          Text(this.hint())
            .fontSize(16)
            .lineHeight(22)
            .fontColor(Color.White)
            .textAlign(TextAlign.Center)
        }
        .onClick(() => {
          if (this.biometricReady && !this.credentialError) this.onRetry();
        })

        // 预留按钮高度，识别期间保持盾牌和提示文字的位置。
        Button(this.actionLabel(), { type: ButtonType.Capsule })
          .margin({ top: 15 })
          .width(120)
          .height(40)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor('#007DFF')
          .visibility(this.credentialError || this.retry || this.showAction ||
            (!this.biometricReady && this.credentialKnown) ? Visibility.Visible : Visibility.Hidden)
          .onClick(() => {
            if (this.credentialError) this.onRefresh();
            else this.onPassword();
          })
      }
      .padding({ left: 20, right: 20 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Black)
    .onAppear(() => {
      this.showBackdrop = true;
      this.actionTimer = setTimeout(() => {
        this.showAction = true;
      }, 3000);
    })
  }
}
