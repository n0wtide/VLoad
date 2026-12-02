export const WALL_ANGLES = [
  "slab",
  "vertical",
  "slight_overhang",
  "steep_overhang",
  "roof",
] as const;

export type WallAngle = (typeof WALL_ANGLES)[number];

export const WALL_ANGLE_LABELS: Record<WallAngle, string> = {
  slab: "Slab",
  vertical: "直壁",
  slight_overhang: "小仰角",
  steep_overhang: "大仰角",
  roof: "屋檐",
};

export const CLIMB_STYLES = [
  "coordination",
  "balance",
  "power",
  "technique",
  "endurance",
] as const;

export type ClimbStyle = (typeof CLIMB_STYLES)[number];

export const CLIMB_STYLE_LABELS: Record<ClimbStyle, string> = {
  coordination: "协调",
  balance: "平衡",
  power: "力量",
  technique: "技巧",
  endurance: "耐力",
};

export const CLIMB_TECHNIQUES = [
  "crimp",
  "sloper",
  "pinch",
  "shoulder_back",
  "tension",
] as const;

export type ClimbTechnique = (typeof CLIMB_TECHNIQUES)[number];

export const CLIMB_TECHNIQUE_LABELS: Record<ClimbTechnique, string> = {
  crimp: "crimp",
  sloper: "sloper",
  pinch: "pinch",
  shoulder_back: "肩背",
  tension: "tension",
};

export const ATTEMPT_BUCKETS = [
  "flash",
  "2",
  "3",
  "4",
  "5",
  "6",
  "7",
  "gt7",
  "project",
] as const;

export type AttemptBucket = (typeof ATTEMPT_BUCKETS)[number];

export const ATTEMPT_BUCKET_LABELS: Record<AttemptBucket, string> = {
  flash: "Flash",
  "2": "2把",
  "3": "3把",
  "4": "4把",
  "5": "5把",
  "6": "6把",
  "7": "7把",
  gt7: ">7把",
  project: "未完攀",
};

export const ATTEMPT_RESULTS = ["sent", "unfinished"] as const;

export type AttemptResult = (typeof ATTEMPT_RESULTS)[number];

export const ATTEMPT_RESULT_LABELS: Record<AttemptResult, string> = {
  sent: "完攀",
  unfinished: "未完攀",
};

export const PROBLEM_STATUSES = ["sent", "projecting", "archived"] as const;

export type ProblemStatus = (typeof PROBLEM_STATUSES)[number];

export const PROBLEM_STATUS_LABELS: Record<ProblemStatus, string> = {
  sent: "已完攀",
  projecting: "死磕中",
  archived: "已换线归档",
};
