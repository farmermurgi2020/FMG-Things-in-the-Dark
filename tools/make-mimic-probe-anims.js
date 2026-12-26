// Mimic risk test (RM-24): lets a zombie play the player's own movement clips. Writes one small animation entry per pose and
// weapon type into 42/media/AnimSets/zombie/idle (names start with fmg_titd_mimicprobe_). The clips are vanilla's; only
// their names are read from vanilla's player entries. Test code: remove together with the MimicProbe Lua files.
//   node tools/make-mimic-probe-anims.js            write
//   node tools/make-mimic-probe-anims.js --remove   delete them all
const fs = require("fs"), path = require("path");
const GAME = process.env.PZ_DIR || "D:/SteamLibrary/steamapps/common/ProjectZomboid";
const SETS = GAME + "/media/AnimSets/player/", CLIPS = GAME + "/media/anims_X/Bob";
const OUT = path.join(__dirname, "../FMGThingsInTheDark/42/media/AnimSets/zombie/idle");
const HIT = path.join(__dirname, "../FMGThingsInTheDark/42/media/AnimSets/zombie/hitreaction");
const PRE = "fmg_titd_mimicprobe_";

for (const dir of [OUT, HIT]) {
  fs.mkdirSync(dir, { recursive: true });
  for (const f of fs.readdirSync(dir)) if (f.startsWith(PRE)) fs.unlinkSync(path.join(dir, f));
}
if (process.argv.includes("--remove")) { console.log("removed"); process.exit(0); }

const clips = new Map(fs.readdirSync(CLIPS).map(f => { const n = f.replace(/\.[^.]+$/, ""); return [n.toLowerCase(), n]; }));
// every clip an entry names, in order: its own first, then its blends
const names = f => [...fs.readFileSync(SETS + f, "utf8").matchAll(/<m_AnimName>([^<]+)/g)].map(m => m[1]);

// weapon type -> vanilla entry per pose. Strafe entries list: idle, idle, forward, back, right, left.
const C = {
  one:      { idle: "idle/Idle", walk: "movement/defaultWalk", run: "run/defaultRun", sprint: "sprint/defaultSprint", sneak: "idle/sneakidle", sneakwalk: "movement/sneakWalk", strafe: "strafe/strafeDefault", hit: "Bob_Attack1Hand01_Hit" },
  two:      { idle: "idle/Idle2Handed", walk: "movement/walk2handed", run: "run/run2hands", sprint: "sprint/sprint2handed", sneak: "idle/sneakidle2handed", sneakwalk: "movement/sneakWalk2handed", strafe: "strafe/strafe2handed", hit: "Bob_AttackBat01_Hit" },
  heavy:    { idle: "idle/IdleHeavy", walk: "movement/walkHeavy", run: "run/runHeavy", sprint: "sprint/sprintHeavy", sneak: "idle/sneakidleHeavy", sneakwalk: "movement/sneakWalkHeavy", strafe: "strafe/strafeHeavy", hit: "Bob_Attack2H_Heavy01_Hit" },
  spear:    { idle: "idle/IdleSpear", walk: "movement/walkSpear", run: "run/runSpear", sprint: "sprint/sprintSpear", sneak: "idle/sneakidleSpear", sneakwalk: "movement/sneakWalkSpear", strafe: "strafe/strafeSpear", hit: "Bob_AttackSpear01_Hit" },
  handgun:  { idle: "idle/IdleHandgun", walk: "movement/walkhandgun", run: "run/RunHandgun", sprint: "sprint/sprintHandgun", sneak: "idle/sneakidleHandgun", sneakwalk: "movement/sneakWalkHandgun", strafe: "strafe/strafeHandgun", hit: "Bob_AttackHandgun" },
  firearm:  { idle: "idle/IdleRifle", walk: "movement/walkrifle", run: "run/runRifle", sprint: "sprint/sprintFirearm", sneak: "idle/sneakidleRifle", sneakwalk: "movement/sneakWalkRifle", strafe: "strafe/strafeRifle", hit: "Bob_AttackRifle" },
  chainsaw: { idle: "idle/IdleChainsaw", walk: "movement/walkChainsaw", run: "run/runChainsaw", sprint: "sprint/defaultSprint", sneak: "idle/sneakidle2handed", sneakwalk: "movement/sneakWalk2handed", strafe: "strafe/strafeChainsaw", hit: "Bob_AttackChainsaw01_CritHit" },
};
const SPEED = { idle: 0.48, walk: 1.0, run: 1.0, sprint: 0.96, sneak: 0.48, sneakwalk: 1.0, aim: 0.48 };

let made = 0;
function write(key, clip, speed, looped, dir = OUT) {
  const real = clips.get(clip.toLowerCase());
  if (!real) throw Error(`${key}: vanilla has no clip ${clip}`);
  const id = key.replace(/_/g, "");
  fs.writeFileSync(path.join(dir, PRE + key + ".xml"), `<?xml version="1.0" encoding="utf-8"?>
<animNode>
	<m_Name>FMGTitDMimicProbe${id}</m_Name>
	<m_AnimName>${real}</m_AnimName>
	<m_ConditionPriority>300</m_ConditionPriority>
	<m_Looped>${looped}</m_Looped>
	<m_BlendTime>${looped ? "0.20" : "0.05"}</m_BlendTime>
	<m_BlendOutTime>0.20</m_BlendOutTime>
	<m_deferredBoneAxis>Y</m_deferredBoneAxis>
	<m_SpeedScale>${speed.toFixed(2)}</m_SpeedScale>
	<m_SyncTrackingEnabled>false</m_SyncTrackingEnabled>
	<m_useDeferredMovement>false</m_useDeferredMovement>
	<m_Conditions><m_Name>fmgTitDMimicProbe</m_Name><m_Type>BOOL</m_Type><m_Value>true</m_Value></m_Conditions>
${dir === HIT ? "" : `	<m_Conditions><m_Name>fmgTitDMimicAnim</m_Name><m_Type>STRING</m_Type><m_Value>${key}</m_Value></m_Conditions>
`}</animNode>
`);
  made++;
}
for (const [cls, c] of Object.entries(C)) {
  for (const p of ["idle", "walk", "run", "sprint", "sneak", "sneakwalk"]) write(`${p}_${cls}`, names(c[p] + ".xml")[0], SPEED[p], true);
  const s = names(c.strafe + ".xml");
  ["aim", null, "aimfwd", "aimback", "aimright", "aimleft"].forEach((p, i) => p && write(`${p}_${cls}`, s[i], p === "aim" ? SPEED.aim : 1, true));
  // two copies of every attack, used in turn, so a quick second shot starts its clip again
  for (const n of [1, 2]) write(`attack${n}_${cls}`, c.hit, 1, false);
}
for (const n of [1, 2]) { write(`attack${n}_barehand`, "Bob_Shove", 1, false); write(`attack${n}_knife`, "Bob_AttackKnife01_Hit", 1, false); }
write("climbstart", "Bob_ClimbFence_Start", 1.2, false);
write("climbover", "Bob_ClimbFence_Success", 1.2, false);
// a flinch that starts anyway: over in a moment, or the zombie stays stuck in it
write("recover", "Bob_AttackHandgun", 8, false, HIT);
console.log(made + " entries written");
