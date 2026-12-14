import type {LocalFrame} from './neural-format.ts';

export function viewAspect(width:number,height:number){
  return width>0&&height>0&&Number.isFinite(width/height)?width/height:16/9;
}

/** The camera projects through the actual window, including ultrawide.
 * A native frame uses square pixels. Only the optional local processor
 * needs a fixed transport size. In that case the drawing buffer samples
 * the same frustum with non-square pixels, which the compositor maps
 * back onto the full window. Never crop or change the vertical FOV. */
export function desktopBuffer(format:LocalFrame,aspect:number,processing:boolean){
  if(processing)return {width:format.width,height:format.height};
  const height=Math.min(format.height,Math.max(1,Math.floor(6144/aspect)));
  return {width:Math.max(1,Math.round(height*aspect)),height};
}

/** Restore square pixels on export only, never on the animation path. */
export function displayPhoto(source:HTMLCanvasElement,format:LocalFrame|null,aspect:number){
  if(!format)return source;
  const {width,height}=desktopBuffer(format,aspect,false);
  if(source.width===width&&source.height===height)return source;
  const result=document.createElement('canvas');
  result.width=width;result.height=height;
  const ctx=result.getContext('2d',{alpha:false});
  if(!ctx)return source;
  ctx.imageSmoothingQuality='high';
  ctx.drawImage(source,0,0,width,height);
  return result;
}
