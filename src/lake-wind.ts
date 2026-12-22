/** Heading is clockwise from -Z. The rig and nearby linen see the same
 * westerly gust; trim and the sail's relative bearing determine thrust. */
export function lakeWind(time:number){
  const direction=Math.PI*.5+.23*Math.sin(.053*time);
  const gust=.94+.06*Math.sin(time*.27);
  return {direction,gust,x:Math.sin(direction)*gust,z:-Math.cos(direction)*gust};
}

export function sailDrive(time:number,heading:number,trim:number){
  const {direction,gust}=lakeWind(time);
  const relative=direction-heading;
  return {heel:.038*trim*gust*Math.sin(relative),
    speed:(5.95+1.18*Math.cos(relative)+.64*Math.sin(relative)**2)*gust};
}
