import { uiMaterial } from '@kit.ArkUI';

const supported: boolean = uiMaterial.isImmersiveMaterialSupported();

// The sheet owns the filter. Its scrolling children share this single backdrop.
export const SHEET_MATERIAL: uiMaterial.ImmersiveMaterial | undefined = supported
  ? new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.REGULAR })
  : undefined;

export const DIALOG_MATERIAL: uiMaterial.ImmersiveMaterial | undefined = supported
  ? new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.THICK })
  : undefined;

export const HUB_BAR_MATERIAL: uiMaterial.ImmersiveMaterial | undefined = supported
  ? new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
    colorInvert: true,
    interactive: true,
    lightEffect: { color: Color.White }
  })
  : undefined;

export const CONTROL_MATERIAL: uiMaterial.ImmersiveMaterial | undefined = supported
  ? new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    interactive: true,
    lightEffect: { color: Color.White }
  })
  : undefined;
