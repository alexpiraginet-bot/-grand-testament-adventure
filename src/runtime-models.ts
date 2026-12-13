import roster from './data/tripo-assets.json' with {type:'json'};

// Legacy closed-house models stay in the reviewed archive for reproducible
// older builds. Only the procedural open buildings are in the playable scene.
export const RUNTIME_MODELS=(Object.keys(roster.assets) as (keyof typeof roster.assets)[])
  .filter(id=>roster.assets[id].status==='runtime'&&!id.startsWith('casa-basalto-'));

// Preserve the reviewed legacy catalogue for compatibility. This scene grows
// its own foliage, so none of the five replaced GLBs need a startup request.
const replacedByGrove=new Set(['oliveira-a','oliveira-b','arvore-espinhosa','junco','arbusto-seco']);
export const STARTUP_MODELS=RUNTIME_MODELS.filter(id=>!replacedByGrove.has(id));
