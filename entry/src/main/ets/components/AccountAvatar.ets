import { MailAccount, MockData } from '../core/model/MailModels';

@Builder
export function AccountAvatar(account: MailAccount, diameter: number) {
  Stack({ alignContent: Alignment.Center }) {
    if (account.avatarPixelMap !== null) {
      Image(account.avatarPixelMap)
        .width(diameter)
        .height(diameter)
        .objectFit(ImageFit.Cover)
        .borderRadius(diameter / 2)
    } else {
      Circle().width(diameter).height(diameter).fill(account.color)
      Text(MockData.avatarChar(account.displayName))
        .fontSize(Math.round(diameter * 0.39))
        .fontWeight(FontWeight.Medium)
        .fontColor(Color.White)
    }
  }
  .width(diameter)
  .height(diameter)
  .accessibilityLevel('no')
}
