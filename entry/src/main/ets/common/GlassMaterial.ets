import { uiMaterial } from '@kit.ArkUI';

export class GlassMaterial {
  private static readonly BUTTON_MAT: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    colorInvert: true,
    applyShadow: true,
    interactive: true,
    lightEffect: { color: Color.White }
  });

  private static readonly PILL_MAT: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.REGULAR,
    colorInvert: true,
    applyShadow: true,
    interactive: true
  });

  private static readonly ROW_MAT: uiMaterial.Material = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    colorInvert: true,
    applyShadow: true,
    interactive: true
  });

  static supported(): boolean {
    return uiMaterial.isImmersiveMaterialSupported();
  }

  static button(): uiMaterial.Material {
    return GlassMaterial.BUTTON_MAT;
  }

  static pill(): uiMaterial.Material {
    return GlassMaterial.PILL_MAT;
  }

  static row(): uiMaterial.Material {
    return GlassMaterial.ROW_MAT;
  }
}
