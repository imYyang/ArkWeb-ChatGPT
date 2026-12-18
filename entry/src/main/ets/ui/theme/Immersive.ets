import { uiMaterial } from '@kit.ArkUI';

// The sheet owns the filter. Its scrolling children share this single backdrop.
export const SHEET_MATERIAL: uiMaterial.ImmersiveMaterial | undefined =
  uiMaterial.isImmersiveMaterialSupported()
    ? new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.REGULAR })
    : undefined;

export const CONTROL_MATERIAL: uiMaterial.ImmersiveMaterial | undefined = SHEET_MATERIAL
  ? new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    interactive: true,
    lightEffect: { color: Color.White }
  })
  : undefined;
