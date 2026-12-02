import Foundation

public enum DefaultGyms {
    public static let all: [GymRecord] = {
        do {
            return try JSONDecoder().decode([GymRecord].self, from: Data(json.utf8))
        } catch {
            preconditionFailure("Invalid bundled gym seed: \(error)")
        }
    }()

    // BEGIN_SEED_GYMS_JSON
    private static let json = #"""
[
  {
    "id": "yanlang",
    "name": "岩浪攀岩",
    "brand": null,
    "branchName": "博今商务广场店",
    "latitude": 22.532898,
    "longitude": 114.021962,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "8 色贴条对应 V0–V7+ 区间。",
    "gradeBands": [
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "V0-V1", "label": "粉 (V0-V1)", "colorHex": "#e574a1", "textColorHex": "#111827", "nominalVMin": 0, "nominalVMax": 1, "sortOrder": 0},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "V1-V2", "label": "绿 (V1-V2)", "colorHex": "#79a878", "textColorHex": "#052e16", "nominalVMin": 1, "nominalVMax": 2, "sortOrder": 1},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "V2-V3", "label": "黄 (V2-V3)", "colorHex": "#ebd042", "textColorHex": "#111827", "nominalVMin": 2, "nominalVMax": 3, "sortOrder": 2},
      {"code": "orange", "colorName": "橙", "gymGradeLabel": "V3-V4", "label": "橙 (V3-V4)", "colorHex": "#f08420", "textColorHex": "#111827", "nominalVMin": 3, "nominalVMax": 4, "sortOrder": 3},
      {"code": "red", "colorName": "红", "gymGradeLabel": "V4-V5", "label": "红 (V4-V5)", "colorHex": "#c4243b", "textColorHex": "#ffffff", "nominalVMin": 4, "nominalVMax": 5, "sortOrder": 4},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "V5-V6", "label": "紫 (V5-V6)", "colorHex": "#a65ea8", "textColorHex": "#ffffff", "nominalVMin": 5, "nominalVMax": 6, "sortOrder": 5},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "V6-V7", "label": "蓝 (V6-V7)", "colorHex": "#5798d6", "textColorHex": "#0f172a", "nominalVMin": 6, "nominalVMax": 7, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "V7-V7+", "label": "黑 (V7-V7+)", "colorHex": "#292328", "textColorHex": "#ffffff", "nominalVMin": 7, "nominalVMax": 8, "sortOrder": 7}
    ]
  },
  {
    "id": "pulan-sz-yongxinhui",
    "name": "普岚攀岩（永新汇店）",
    "brand": "普岚攀岩",
    "branchName": "永新汇店",
    "latitude": 22.512088,
    "longitude": 113.914172,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "通用 V0–V7+ 色标占位，待现场照片校准。",
    "gradeBands": [
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "V0-V1", "label": "粉 (V0-V1)", "colorHex": "#e574a1", "textColorHex": "#111827", "nominalVMin": 0, "nominalVMax": 1, "sortOrder": 0},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "V1-V2", "label": "绿 (V1-V2)", "colorHex": "#79a878", "textColorHex": "#052e16", "nominalVMin": 1, "nominalVMax": 2, "sortOrder": 1},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "V2-V3", "label": "黄 (V2-V3)", "colorHex": "#ebd042", "textColorHex": "#111827", "nominalVMin": 2, "nominalVMax": 3, "sortOrder": 2},
      {"code": "orange", "colorName": "橙", "gymGradeLabel": "V3-V4", "label": "橙 (V3-V4)", "colorHex": "#f08420", "textColorHex": "#111827", "nominalVMin": 3, "nominalVMax": 4, "sortOrder": 3},
      {"code": "red", "colorName": "红", "gymGradeLabel": "V4-V5", "label": "红 (V4-V5)", "colorHex": "#c4243b", "textColorHex": "#ffffff", "nominalVMin": 4, "nominalVMax": 5, "sortOrder": 4},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "V5-V6", "label": "紫 (V5-V6)", "colorHex": "#a65ea8", "textColorHex": "#ffffff", "nominalVMin": 5, "nominalVMax": 6, "sortOrder": 5},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "V6-V7", "label": "蓝 (V6-V7)", "colorHex": "#5798d6", "textColorHex": "#0f172a", "nominalVMin": 6, "nominalVMax": 7, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "V7-V7+", "label": "黑 (V7-V7+)", "colorHex": "#292328", "textColorHex": "#ffffff", "nominalVMin": 7, "nominalVMax": 8, "sortOrder": 7}
    ]
  },
  {
    "id": "upper-sz-baoan",
    "name": "UPPER 攀岩（宝安壹方城店）",
    "brand": "Upper",
    "branchName": "宝安壹方城店",
    "latitude": 22.556742,
    "longitude": 113.881613,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "Upper 10 色馆内色标。",
    "gradeBands": [
      {"code": "white", "colorName": "白", "gymGradeLabel": null, "label": "白", "colorHex": "#f4f4f6", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": null, "label": "粉", "colorHex": "#ea1882", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "green", "colorName": "绿", "gymGradeLabel": null, "label": "绿", "colorHex": "#35c633", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": null, "label": "黄", "colorHex": "#f4ee24", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "brown", "colorName": "棕", "gymGradeLabel": null, "label": "棕", "colorHex": "#9c3318", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "red", "colorName": "红", "gymGradeLabel": null, "label": "红", "colorHex": "#e3061a", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": null, "label": "紫", "colorHex": "#7b0870", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "dark_green", "colorName": "深绿", "gymGradeLabel": null, "label": "深绿", "colorHex": "#02712c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": null, "label": "蓝", "colorHex": "#0a2887", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 8},
      {"code": "black", "colorName": "黑", "gymGradeLabel": null, "label": "黑", "colorHex": "#141413", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 9}
    ]
  },
  {
    "id": "upper-sz-longhua",
    "name": "UPPER 攀岩（龙华壹方城店）",
    "brand": "Upper",
    "branchName": "龙华壹方城店",
    "latitude": 22.649187,
    "longitude": 114.024122,
    "geofenceRadiusM": 400,
    "hardnessOffset": 0,
    "notes": "Upper 10 色馆内色标。",
    "gradeBands": [
      {"code": "white", "colorName": "白", "gymGradeLabel": null, "label": "白", "colorHex": "#f4f4f6", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": null, "label": "粉", "colorHex": "#ea1882", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "green", "colorName": "绿", "gymGradeLabel": null, "label": "绿", "colorHex": "#35c633", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": null, "label": "黄", "colorHex": "#f4ee24", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "brown", "colorName": "棕", "gymGradeLabel": null, "label": "棕", "colorHex": "#9c3318", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "red", "colorName": "红", "gymGradeLabel": null, "label": "红", "colorHex": "#e3061a", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": null, "label": "紫", "colorHex": "#7b0870", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "dark_green", "colorName": "深绿", "gymGradeLabel": null, "label": "深绿", "colorHex": "#02712c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": null, "label": "蓝", "colorHex": "#0a2887", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 8},
      {"code": "black", "colorName": "黑", "gymGradeLabel": null, "label": "黑", "colorHex": "#141413", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 9}
    ]
  },
  {
    "id": "upper-sz-nanguang",
    "name": "UPPER 攀岩（南光店）",
    "brand": "Upper",
    "branchName": "南光店",
    "latitude": 22.518318,
    "longitude": 113.920373,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "Upper 10 色馆内色标。",
    "gradeBands": [
      {"code": "white", "colorName": "白", "gymGradeLabel": null, "label": "白", "colorHex": "#f4f4f6", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": null, "label": "粉", "colorHex": "#ea1882", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "green", "colorName": "绿", "gymGradeLabel": null, "label": "绿", "colorHex": "#35c633", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": null, "label": "黄", "colorHex": "#f4ee24", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "brown", "colorName": "棕", "gymGradeLabel": null, "label": "棕", "colorHex": "#9c3318", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "red", "colorName": "红", "gymGradeLabel": null, "label": "红", "colorHex": "#e3061a", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": null, "label": "紫", "colorHex": "#7b0870", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "dark_green", "colorName": "深绿", "gymGradeLabel": null, "label": "深绿", "colorHex": "#02712c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": null, "label": "蓝", "colorHex": "#0a2887", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 8},
      {"code": "black", "colorName": "黑", "gymGradeLabel": null, "label": "黑", "colorHex": "#141413", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 9}
    ]
  },
  {
    "id": "upper-sz-shenkang",
    "name": "UPPER 攀岩（深康店）",
    "brand": "Upper",
    "branchName": "深康店",
    "latitude": 22.549774,
    "longitude": 113.993326,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "Upper 10 色馆内色标。",
    "gradeBands": [
      {"code": "white", "colorName": "白", "gymGradeLabel": null, "label": "白", "colorHex": "#f4f4f6", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": null, "label": "粉", "colorHex": "#ea1882", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "green", "colorName": "绿", "gymGradeLabel": null, "label": "绿", "colorHex": "#35c633", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": null, "label": "黄", "colorHex": "#f4ee24", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "brown", "colorName": "棕", "gymGradeLabel": null, "label": "棕", "colorHex": "#9c3318", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "red", "colorName": "红", "gymGradeLabel": null, "label": "红", "colorHex": "#e3061a", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": null, "label": "紫", "colorHex": "#7b0870", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "dark_green", "colorName": "深绿", "gymGradeLabel": null, "label": "深绿", "colorHex": "#02712c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": null, "label": "蓝", "colorHex": "#0a2887", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 8},
      {"code": "black", "colorName": "黑", "gymGradeLabel": null, "label": "黑", "colorHex": "#141413", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 9}
    ]
  },
  {
    "id": "banana-sz-baoan",
    "name": "香蕉攀岩（宝安中心店）",
    "brand": "香蕉攀岩",
    "branchName": "宝安中心店",
    "latitude": 22.559438,
    "longitude": 113.88473,
    "geofenceRadiusM": 200,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-sz-zhuoyuehui",
    "name": "香蕉攀岩（卓悦汇店）",
    "brand": "香蕉攀岩",
    "branchName": "卓悦汇店",
    "latitude": 22.573107,
    "longitude": 114.055076,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-sz-oct",
    "name": "香蕉攀岩（华侨城欢乐时光店）",
    "brand": "香蕉攀岩",
    "branchName": "华侨城欢乐时光店",
    "latitude": 22.546708,
    "longitude": 113.982763,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-sz-kingdee",
    "name": "香蕉攀岩（金蝶店）",
    "brand": "香蕉攀岩",
    "branchName": "金蝶店",
    "latitude": 22.536958,
    "longitude": 113.950146,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-sz-qianhai",
    "name": "香蕉攀岩（前海壹方汇店）",
    "brand": "香蕉攀岩",
    "branchName": "前海壹方汇店",
    "latitude": 22.532129,
    "longitude": 113.892199,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-sz-kaledo",
    "name": "BANANA+（嘉乐道店）",
    "brand": "香蕉攀岩",
    "branchName": "嘉乐道店",
    "latitude": 22.520623,
    "longitude": 113.93325,
    "geofenceRadiusM": 200,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-sz-houhai",
    "name": "香蕉攀岩（后海汇店）",
    "brand": "香蕉攀岩",
    "branchName": "后海汇店",
    "latitude": 22.519334,
    "longitude": 113.935858,
    "geofenceRadiusM": 200,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-sz-linkcity",
    "name": "香蕉攀岩（领展中心城店）",
    "brand": "香蕉攀岩",
    "branchName": "领展中心城店",
    "latitude": 22.538583,
    "longitude": 114.05463,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-sz-incity",
    "name": "香蕉攀岩（iN城市广场店）",
    "brand": "香蕉攀岩",
    "branchName": "iN城市广场店",
    "latitude": 22.542182,
    "longitude": 114.093624,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-zh-wangjiao",
    "name": "香蕉攀岩（珠海香洲旺角荟店）",
    "brand": "香蕉攀岩",
    "branchName": "珠海香洲旺角荟店",
    "latitude": 22.273558,
    "longitude": 113.520544,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "banana-zh-leshi",
    "name": "香蕉攀岩（珠海乐士店）",
    "brand": "香蕉攀岩",
    "branchName": "珠海乐士店",
    "latitude": 22.244515,
    "longitude": 113.511674,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "香蕉攀岩 8 色馆内数字体系（0–20）。",
    "gradeBands": [
      {"code": "gray", "colorName": "灰", "gymGradeLabel": "0", "label": "灰 (0)", "colorHex": "#a0a0a0", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 0},
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "1-2", "label": "粉 (1-2)", "colorHex": "#cd4b8b", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 1},
      {"code": "red", "colorName": "红", "gymGradeLabel": "3-4", "label": "红 (3-4)", "colorHex": "#d51918", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 2},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "5-6", "label": "黄 (5-6)", "colorHex": "#e3c62d", "textColorHex": "#111827", "nominalVMin": null, "nominalVMax": null, "sortOrder": 3},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "7-8", "label": "绿 (7-8)", "colorHex": "#59ac50", "textColorHex": "#052e16", "nominalVMin": null, "nominalVMax": null, "sortOrder": 4},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "9-10", "label": "蓝 (9-10)", "colorHex": "#419bcf", "textColorHex": "#0f172a", "nominalVMin": null, "nominalVMax": null, "sortOrder": 5},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "11-12", "label": "紫 (11-12)", "colorHex": "#7b4590", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "13-20", "label": "黑 (13-20)", "colorHex": "#0d0b0c", "textColorHex": "#ffffff", "nominalVMin": null, "nominalVMax": null, "sortOrder": 7}
    ]
  },
  {
    "id": "fangchengshi-zh",
    "name": "方程式攀岩（珠海店）",
    "brand": "方程式攀岩",
    "branchName": "珠海梅华西路店",
    "latitude": 22.276227,
    "longitude": 113.51372,
    "geofenceRadiusM": 300,
    "hardnessOffset": 0,
    "notes": "通用 V0–V7+ 色标占位，待现场照片校准。",
    "gradeBands": [
      {"code": "pink", "colorName": "粉", "gymGradeLabel": "V0-V1", "label": "粉 (V0-V1)", "colorHex": "#e574a1", "textColorHex": "#111827", "nominalVMin": 0, "nominalVMax": 1, "sortOrder": 0},
      {"code": "green", "colorName": "绿", "gymGradeLabel": "V1-V2", "label": "绿 (V1-V2)", "colorHex": "#79a878", "textColorHex": "#052e16", "nominalVMin": 1, "nominalVMax": 2, "sortOrder": 1},
      {"code": "yellow", "colorName": "黄", "gymGradeLabel": "V2-V3", "label": "黄 (V2-V3)", "colorHex": "#ebd042", "textColorHex": "#111827", "nominalVMin": 2, "nominalVMax": 3, "sortOrder": 2},
      {"code": "orange", "colorName": "橙", "gymGradeLabel": "V3-V4", "label": "橙 (V3-V4)", "colorHex": "#f08420", "textColorHex": "#111827", "nominalVMin": 3, "nominalVMax": 4, "sortOrder": 3},
      {"code": "red", "colorName": "红", "gymGradeLabel": "V4-V5", "label": "红 (V4-V5)", "colorHex": "#c4243b", "textColorHex": "#ffffff", "nominalVMin": 4, "nominalVMax": 5, "sortOrder": 4},
      {"code": "purple", "colorName": "紫", "gymGradeLabel": "V5-V6", "label": "紫 (V5-V6)", "colorHex": "#a65ea8", "textColorHex": "#ffffff", "nominalVMin": 5, "nominalVMax": 6, "sortOrder": 5},
      {"code": "blue", "colorName": "蓝", "gymGradeLabel": "V6-V7", "label": "蓝 (V6-V7)", "colorHex": "#5798d6", "textColorHex": "#0f172a", "nominalVMin": 6, "nominalVMax": 7, "sortOrder": 6},
      {"code": "black", "colorName": "黑", "gymGradeLabel": "V7-V7+", "label": "黑 (V7-V7+)", "colorHex": "#292328", "textColorHex": "#ffffff", "nominalVMin": 7, "nominalVMax": 8, "sortOrder": 7}
    ]
  }
]
"""#
    // END_SEED_GYMS_JSON
}
