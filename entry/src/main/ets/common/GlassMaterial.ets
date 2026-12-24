import { uiMaterial } from '@kit.ArkUI';
import { BlurStrategy, hdsMaterial, ScrollEffectType, TitleBarStyleOptions } from '@kit.UIDesignKit';
import { CoreFeatures } from '../core/common/CoreFeatures';
import { VisualService } from '../core/common/harmony/VisualService';
import { VisualProfile } from '../core/common/harmony/VisualPolicy';

export class GlassMaterial {
  private static readonly BUTTON_MAT: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    colorInvert: false,
    applyShadow: false,
    interactive: true,
    lightEffect: { color: Color.White }
  });

  static button(): uiMaterial.Material | undefined {
    if (CoreFeatures.hdsVisual && !VisualService.current().immersiveMaterial) return undefined;
    return uiMaterial.isImmersiveMaterialSupported() ? GlassMaterial.BUTTON_MAT : undefined;
  }

  static titleBar(scrollable: boolean = true): TitleBarStyleOptions {
    const visual: VisualProfile | null = CoreFeatures.hdsVisual ? VisualService.current() : null;
    const useBlur: boolean = visual === null ? true : visual.titleBarScrollBlur;
    const useMaterial: boolean = visual === null ? true : visual.immersiveMaterial;
    return {
      blurStrategy: useBlur ? BlurStrategy.ENABLE : BlurStrategy.DISABLE,
      scrollEffectOpts: {
        enableScrollEffect: scrollable && useBlur,
        scrollEffectType: ScrollEffectType.GRADUAL_BLUR
      },
      systemMaterialEffect: {
        materialType: useMaterial ? hdsMaterial.MaterialType.IMMERSIVE : hdsMaterial.MaterialType.NONE,
        materialLevel: useMaterial ? hdsMaterial.MaterialLevel.EXQUISITE : hdsMaterial.MaterialLevel.SMOOTH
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
