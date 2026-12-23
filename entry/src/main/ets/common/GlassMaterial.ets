import { uiMaterial } from '@kit.ArkUI';
import { BlurStrategy, hdsMaterial, ScrollEffectType, TitleBarStyleOptions } from '@kit.UIDesignKit';

export class GlassMaterial {
  private static readonly BUTTON_MAT: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    colorInvert: false,
    applyShadow: false,
    interactive: true,
    lightEffect: { color: Color.White }
  });

  static button(): uiMaterial.Material | undefined {
    return uiMaterial.isImmersiveMaterialSupported() ? GlassMaterial.BUTTON_MAT : undefined;
  }

  static titleBar(scrollable: boolean = true): TitleBarStyleOptions {
    return {
      blurStrategy: BlurStrategy.ENABLE,
      scrollEffectOpts: {
        enableScrollEffect: scrollable,
        scrollEffectType: ScrollEffectType.GRADUAL_BLUR
      },
      systemMaterialEffect: {
        materialType: hdsMaterial.MaterialType.IMMERSIVE,
        materialLevel: hdsMaterial.MaterialLevel.EXQUISITE
      },
      originalStyle: {
        backgroundStyle: { backgroundColor: Color.Transparent, maskExtraHeight: 0 },
        contentStyle: {
          titleStyle: { mainTitleColor: $r('app.color.text_main'), mainTitleShadowColor: Color.Transparent },
          backIconStyle: { iconColor: $r('app.color.text_main') },
          menuStyle: { iconColor: $r('app.color.text_main') }
        }
      },
      scrollEffectStyle: {
        backgroundStyle: { backgroundColor: $r('app.color.frost_top'), blurRadius: 28, maskExtraHeight: 0 },
        contentStyle: {
          titleStyle: { mainTitleColor: $r('app.color.text_main'), mainTitleShadowColor: Color.Transparent },
          backIconStyle: { iconColor: $r('app.color.text_main') },
          menuStyle: { iconColor: $r('app.color.text_main') }
        }
      }
    };
  }
}
