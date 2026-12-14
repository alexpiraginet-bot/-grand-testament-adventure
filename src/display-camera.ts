import {PerspectiveCamera} from "three/webgpu";

/** TRAA jitters the projection by fractions of a *render* pixel each frame.
 * Three's setViewOffset assumes square pixels and replaces the lens aspect
 * with fullWidth/fullHeight. On the optional 16:9 transport that would
 * continuously reset the view even after a successful window resize.
 * Keep the lens tied to the display, but the jitter tied to the buffer. */
export class DisplayCamera extends PerspectiveCamera {
  override setViewOffset(fullWidth:number, fullHeight:number, x:number, y:number, width:number, height:number) {
    const aspect = this.aspect;
    super.setViewOffset(fullWidth, fullHeight, x, y, width, height);
    if (this.aspect !== aspect) {
      this.aspect = aspect;
      this.updateProjectionMatrix();
    }
  }
}
