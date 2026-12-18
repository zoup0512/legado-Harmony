import Logger from '../common/utils/Logger';
import { NavItem } from '../componets/dataList/type'
import BookShelf from './view/BookShelf'
import PrivacyFolderView from './view/myCenter/PrivacyFolderView'
import MyCenter from './view/myCenter/MyCenter'
import { emitter } from '@kit.BasicServicesKit'
import { image } from '@kit.ImageKit'
import { ThemeStorageKey } from '../common/constants/Theme'
import { ThemeItem } from '../common/model/Theme'
import { WindowAbility } from '../entryability/WindowAbility'
import { statusBarContentColorFor } from '../common/utils/ThemeManager'
import BrightnessUtil from '../../common/utils/BrightnessUtil'
import PrivacyOnboarding, { PrivacyOnboardingStore } from '../privacy/PrivacyOnboarding'
import privacySessionService from '../privacy/PrivacySessionService'
import privacyForeground from '../privacy/PrivacyForeground'
import { AdaptiveLayout } from '../common/utils/AdaptiveLayout'

const SHELF_TAB: number = 0
const PRIVACY_TAB: number = 1
const MINE_TAB: number = 2
const PRIVACY_TAB_ICON_ID: string = 'tab_privacy_icon'

@Entry
@Component
struct Main {
  @State currentTabIndex: number = 0
  @StorageLink('bottomRectHeight') bottomRectHeight: number = 0
  @StorageLink('topRectHeight') topRectHeight: number = 0
  @StorageProp('windowWidthVp') @Watch('onWindowSizeChanged') windowWidthVp: number = 0
  @StorageProp('windowHeightVp') @Watch('onWindowSizeChanged') windowHeightVp: number = 0
  @StorageProp('leftRectWidth') leftRectWidth: number = 0
  @StorageProp('rightRectWidth') rightRectWidth: number = 0
  @State layoutWidth: number = 0
  @State layoutHeight: number = 0
  tabController: TabsController = new TabsController()
  // 主题颜色
  @StorageProp(ThemeStorageKey.THEME) @Watch('applyStatusBarColor') theme: ThemeItem = {} as ThemeItem
  // 首页是否在前台；隐私 Tab 只有在首页可见且选中时才加载私密书籍
  @State pageVisible: boolean = true
  // 每次主动切到隐私 Tab 时递增，触发一次指纹/人脸自动解锁
  @State privacyEnterSeq: number = 0
  @State private privacyLocked: boolean = true
  private previousTab: number = SHELF_TAB
  private foregroundEpoch: number = -1
  private unsubscribePrivacy?: () => void
  // 首次进入书架的隐私文件夹引导
  @State onboardingVisible: boolean = false
  @State onboardingX: number = 0
  @State onboardingY: number = 0
  private onboardingTimer: number = -1

  onPageHide(): void {
    this.pageVisible = false
    this.cancelOnboardingTimer()
    this.onboardingVisible = false
    // 其他页面都是浅色背景，离开首页时恢复黑色状态栏文字
    WindowAbility.getInstance().setStatusBarContentColor('#000000', this.getUIContext().getHostContext())
  }

  // 首页顶部是主题色沉浸式背景，状态栏文字随主题深浅切换黑/白
  applyStatusBarColor() {
    if (!this.pageVisible) return
    const color = this.showPrivacyLock() ? '#FFFFFF' : statusBarContentColorFor(this.theme.mainColor)
    WindowAbility.getInstance().setStatusBarContentColor(color, this.getUIContext().getHostContext())
  }

  private showPrivacyLock(): boolean {
    return this.currentTabIndex === PRIVACY_TAB && this.privacyLocked
  }

  switchTab(targetIndex: number) {
    if (targetIndex === this.currentTabIndex) return
    if (targetIndex === PRIVACY_TAB) {
      this.previousTab = this.currentTabIndex
      if (privacySessionService.isUnlocked()) privacySessionService.lock()
      this.privacyEnterSeq++
    } else if (this.currentTabIndex === PRIVACY_TAB) {
      privacySessionService.lock()
    }
    this.currentTabIndex = targetIndex
    this.applyStatusBarColor()
  }

  onPageShow(): void {
    this.pageVisible = true
    if (AppStorage.get<boolean>('RETURN_TO_BOOKSHELF')) {
      AppStorage.setOrCreate('RETURN_TO_BOOKSHELF', false)
      this.switchTab(SHELF_TAB)
      this.tabController.changeIndex(SHELF_TAB)
    }
    // 从密码页返回仍在同一次前台会话内，避免再次拉起生物认证。
    const epoch = privacyForeground.getEpoch()
    if (this.showPrivacyLock() && epoch !== this.foregroundEpoch) this.privacyEnterSeq++
    this.foregroundEpoch = epoch
    // 退出阅读页面后恢复系统亮度
    BrightnessUtil.setBrightness('default', -1)
    // 退出阅读页面后显示状态栏
    WindowAbility.getInstance().toggleWindowSystemBar(['status', 'navigation'], this.getUIContext().getHostContext());
    this.applyStatusBarColor()
    this.scheduleOnboarding()
  }

  onBackPress(): boolean | void {
    if (this.showPrivacyLock()) {
      this.tabController.changeIndex(this.previousTab)
      return true
    }
    if (this.onboardingVisible) {
      this.closeOnboarding(false)
      return true
    }
  }

  private usesRail(): boolean {
    return AdaptiveLayout.usesNavigationRail(this.windowWidthVp || this.layoutWidth)
  }

  private onWindowSizeChanged(): void {
    // 不保留旧导航位置，也不将仅因旋转/分屏而隐藏的引导标记为已读。
    this.cancelOnboardingTimer()
    this.onboardingVisible = false
    if (this.pageVisible && this.currentTabIndex === SHELF_TAB) this.scheduleOnboarding()
  }

  // 等书架和底部导航/侧边导航完成布局后再定位隐私入口
  private scheduleOnboarding(): void {
    if (!this.pageVisible || this.currentTabIndex !== SHELF_TAB ||
      this.onboardingVisible || this.onboardingTimer !== -1 || !PrivacyOnboardingStore.shouldShow()) return
    this.onboardingTimer = setTimeout((): void => {
      this.onboardingTimer = -1
      if (!this.pageVisible || this.currentTabIndex !== SHELF_TAB || !PrivacyOnboardingStore.shouldShow()) return
      this.locatePrivacyTab()
      this.onboardingVisible = true
    }, 600)
  }

  private cancelOnboardingTimer(): void {
    if (this.onboardingTimer !== -1) clearTimeout(this.onboardingTimer)
    this.onboardingTimer = -1
  }

  private locatePrivacyTab(): void {
    const ui = this.getUIContext()
    try {
      const info = ui.getComponentUtils().getRectangleById(PRIVACY_TAB_ICON_ID)
      if (info.size.width > 0) {
        this.onboardingX = ui.px2vp(info.windowOffset.x + info.size.width / 2)
        this.onboardingY = ui.px2vp(info.windowOffset.y + info.size.height / 2)
        return
      }
    } catch (_) {
      // 取不到组件位置时只按当前窗口估算，不能使用物理屏幕尺寸
    }
    const width = this.windowWidthVp || this.layoutWidth
    const height = this.windowHeightVp || this.layoutHeight
    this.onboardingX = this.usesRail() ? this.leftRectWidth + 40 : width / 2
    this.onboardingY = this.usesRail() ? (height - this.bottomRectHeight) / 2 :
      height - this.bottomRectHeight - 36
  }

  private closeOnboarding(openPrivacy: boolean): void {
    PrivacyOnboardingStore.markShown()
    this.onboardingVisible = false
    if (openPrivacy) this.tabController.changeIndex(PRIVACY_TAB)
  }

  screenShot() {
    // 切换回首页
    let index = this.currentTabIndex
    this.tabController.changeIndex(0)
    this.getUIContext().getComponentSnapshot().get('main', ((err: Error, pixmap: image.PixelMap) => {
      if (err) {
        Logger.error('Index.screenShot failed', Logger.errorSummary(err))
        return
      }
      AppStorage.setOrCreate('screen_shot', pixmap)
    }))
    // 恢复当前页
    this.tabController.changeIndex(index)
  }

  aboutToAppear(): void {
    this.privacyLocked = !privacySessionService.isUnlocked()
    this.unsubscribePrivacy = privacySessionService.onStateChanged((locked: boolean): void => {
      this.privacyLocked = locked
      this.applyStatusBarColor()
    })
    // 退出阅读页面后显示状态栏
    WindowAbility.getInstance().toggleWindowSystemBar(['status', 'navigation'], this.getUIContext().getHostContext());
    // 注册监听截图事件 用于我的页面下主题设置预览
    emitter.on('screen_shot', () => {
      this.screenShot()
    })
  }

  aboutToDisappear(): void {
    this.unsubscribePrivacy?.()
    this.unsubscribePrivacy = undefined
  }

  @Builder
  TabBuilder(index = 0, name: string, icon_select: Resource, unselected: Resource) {
    if (index === PRIVACY_TAB) {
      // 隐私入口用圆形底突出显示：未选中为浅色底 + 主题色锁，选中为主题色底 + 白色锁
      Column() {
        Row() {
          Image(icon_select).width(18).height(18)
            .draggable(false)
            .fillColor(this.currentTabIndex === index ? Color.White : this.theme.mainColor)
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.currentTabIndex === index ? this.theme.mainColor : this.theme.secondColor)
        .id(PRIVACY_TAB_ICON_ID)

        Text(name).fontSize(11).margin({ top: 3 })
          .fontColor(this.currentTabIndex === index ? this.theme.mainColor : '#000000')
      }
      .width('100%')
      .height(this.usesRail() ? 80 : '100%')
      .justifyContent(FlexAlign.Center)
      .accessibilityText('隐私文件夹')
    } else {
      Column() {
        Flex({
          direction: FlexDirection.Column,
          alignItems: ItemAlign.Center,
          justifyContent: FlexAlign.Center
        }) {
          Image(this.currentTabIndex === index ? icon_select : unselected).height(25)
            .draggable(false)
            .fillColor(this.currentTabIndex === index ? this.theme.mainColor : '#000000')
          Text(name).fontSize(11).margin(5).fontColor(this.currentTabIndex === index ? this.theme.mainColor : '#000000')
        }
      }
      .width('100%')
      .margin({ top: 4 })
      .height(this.usesRail() ? 80 : '100%')
    }
  }

  nav: NavItem[] = [
    new NavItem(SHELF_TAB, $r("app.media.HOME_theme"), $r('app.media.HOME_line'), '书架'),
    new NavItem(PRIVACY_TAB, $r('app.media.privacy_lock'), $r('app.media.privacy_lock'), '隐私'),
    new NavItem(MINE_TAB, $r('app.media.MINE_theme'), $r('app.media.MINE_line'), '我的')
  ]

  build() {
    Stack() {
      Column() {
        Tabs({
          index: this.currentTabIndex,
          barPosition: this.usesRail() ? BarPosition.Start : BarPosition.End,
          controller: this.tabController
        }) {
          ForEach(this.nav, (item: NavItem) => {
            TabContent() {
              Column() {
                if (item.index === SHELF_TAB) {
                  BookShelf()
                } else if (item.index === PRIVACY_TAB) {
                  PrivacyFolderView({
                    visible: this.pageVisible && this.currentTabIndex === PRIVACY_TAB,
                    enterSeq: this.privacyEnterSeq,
                    embedded: true
                  })
                } else if (item.index === MINE_TAB) {
                  MyCenter()
                }
              }
            }.tabBar(
              this.TabBuilder(item.index, item.title, item.selectImg, item.unselected)
            )
          })
        }
        // 不允许左右滑动切换，避免误滑进隐私页
        .scrollable(false)
        .vertical(this.usesRail())
        .barWidth(this.usesRail() ? (this.showPrivacyLock() ? 0 : 80) : '100%')
        .barHeight(this.usesRail() ? '100%' : (this.showPrivacyLock() ? 0 : 56))
        // 内容区与底部导航之间的分隔线
        .divider({ strokeWidth: this.showPrivacyLock() ? 0 : 0.5, color: 'rgba(0, 0, 0, 0.12)' })
        .barBackgroundColor(Color.White)
        .padding(this.showPrivacyLock() ? 0 :
          { bottom: this.bottomRectHeight, left: this.leftRectWidth, right: this.rightRectWidth })
        .onAnimationStart((index, targetIndex) => {
          this.switchTab(targetIndex)
        })
        .onChange((index: number) => {
          this.switchTab(index)
        })
      }
      .width("100%")
      .height("100%")
      .id('main')

      if (this.onboardingVisible) {
        PrivacyOnboarding({
          centerX: this.onboardingX,
          centerY: this.onboardingY,
          viewportWidth: this.windowWidthVp || this.layoutWidth,
          viewportHeight: this.windowHeightVp || this.layoutHeight,
          rail: this.usesRail(),
          onTry: (): void => this.closeOnboarding(true),
          onLater: (): void => this.closeOnboarding(false)
        })
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, area: Area) => {
      const width = Number(area.width)
      const height = Number(area.height)
      if (width !== this.layoutWidth || height !== this.layoutHeight) {
        this.layoutWidth = width
        this.layoutHeight = height
        this.onWindowSizeChanged()
      }
    })
  }
}
