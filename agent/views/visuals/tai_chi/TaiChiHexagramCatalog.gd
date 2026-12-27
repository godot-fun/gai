class_name TaiChiHexagramCatalog
extends RefCounted

## Complete definitions for the King Wen sequence. Each entry keeps its identity,
## source text, and plain-language guidance together. Trigram indices use the
## shared 乾、兑、离、震、巽、坎、艮、坤 order.

class HexagramEntry extends RefCounted:
	var number: int
	var value: int
	var name: String
	var full_name: String
	var symbol: String
	var upper_name: String
	var upper_element: String
	var lower_name: String
	var lower_element: String
	var judgment: String
	var image: String
	var theme: String
	var interpretation: String
	var advice: String
	var avoid: String


	func _init(entry_number: int, entry_value: int, entry_name: String, entry_full_name: String, entry_symbol: String, entry_upper_name: String, entry_upper_element: String, entry_lower_name: String, entry_lower_element: String, entry_judgment: String, entry_image: String, entry_theme: String, entry_interpretation: String, entry_advice: String, entry_avoid: String) -> void:
		number = entry_number
		value = entry_value
		name = entry_name
		full_name = entry_full_name
		symbol = entry_symbol
		upper_name = entry_upper_name
		upper_element = entry_upper_element
		lower_name = entry_lower_name
		lower_element = entry_lower_element
		judgment = entry_judgment
		image = entry_image
		theme = entry_theme
		interpretation = entry_interpretation
		advice = entry_advice
		avoid = entry_avoid
		pass

const TRIGRAM_COUNT := 8
const HEXAGRAM_COUNT := TRIGRAM_COUNT * TRIGRAM_COUNT
const HEXAGRAM_HALF_COUNT := HEXAGRAM_COUNT >> 1
const TRIGRAM_NAMES := ["乾", "兑", "离", "震", "巽", "坎", "艮", "坤"]
const TRIGRAM_ELEMENTS := ["天", "泽", "火", "雷", "风", "水", "山", "地"]
const TRIGRAM_VALUES := [7, 6, 5, 4, 3, 2, 1, 0]
## Clockwise from the top: 乾、巽、坎、艮、坤、震、离、兑.
const COMPASS_ORDER := [0, 4, 5, 6, 7, 3, 2, 1]
const ORBIT_RADIUS_RATIO := 0.34
const HEXAGRAM_RING_RADIUS_RATIO := 0.438
const HEXAGRAM_LINE_COUNT := 6
const HEXAGRAM_HIGHLIGHT_SCALE := 1.18
const ORBIT_TRIGRAM_MAX_WIDTH := 76.0
const ORBIT_TRIGRAM_WIDTH_RATIO := 0.085
const ORBIT_TRIGRAM_LINE_GAP := 13.0
const ORBIT_TRIGRAM_LINE_WIDTH := 5.0
const ORBIT_LABEL_MAX_GAP := 72.0
const ORBIT_LABEL_GAP_RATIO := 0.085
## number, name, upper, lower, judgment, image, theme, interpretation, advice, avoid
const ENTRIES := [
	[1, "乾", 0, 0, "元亨利贞。", "天行健，君子以自强不息。", "主动开创，刚健有为", "能量充足、方向清楚，适合承担责任并推动重要事情。", "确立目标，持续行动", "自满冒进，刚愎独断"],
	[2, "坤", 7, 7, "元亨，利牝马之贞。君子有攸往，先迷后得主，利。西南得朋，东北丧朋。安贞吉。", "地势坤，君子以厚德载物。", "厚德承载，顺势成事", "当前更适合配合、积累和承接，以稳定耐力支持长期成果。", "包容协作，稳步积累", "争强抢先，失去耐心"],
	[3, "屯", 5, 3, "元亨，利贞。勿用有攸往，利建侯。", "云雷，屯；君子以经纶。", "起步艰难，先立根基", "事情尚在萌芽，混乱和阻力正常，先建立秩序再求速度。", "拆小目标，寻找帮手", "仓促扩张，急于见效"],
	[4, "蒙", 6, 5, "亨。匪我求童蒙，童蒙求我。初筮告，再三渎，渎则不告。利贞。", "山下出泉，蒙；君子以果行育德。", "保持谦逊，主动求教", "信息和经验不足，承认未知并接受指导会少走弯路。", "认真学习，验证认知", "不懂装懂，反复试探"],
	[5, "需", 5, 0, "有孚，光亨，贞吉。利涉大川。", "云上于天，需；君子以饮食宴乐。", "耐心等待，准备充分", "条件正在形成，眼下宜蓄势而非强推，时机成熟自然可行。", "补足资源，耐心观察", "焦虑催促，贸然涉险"],
	[6, "讼", 0, 5, "有孚窒惕，中吉，终凶。利见大人，不利涉大川。", "天与水违行，讼；君子以作事谋始。", "减少争执，谋定后动", "立场冲突正在增加，继续硬碰可能两败俱伤，应先厘清规则。", "保留证据，寻求调解", "意气用事，争到底"],
	[7, "师", 7, 5, "贞，丈人吉，无咎。", "地中有水，师；君子以容民畜众。", "组织协作，纪律先行", "任务需要团队和明确指挥，统一目标比个人表现更重要。", "明确职责，稳住队伍", "各自为战，滥用权力"],
	[8, "比", 5, 7, "吉。原筮元永贞，无咎。不宁方来，后夫凶。", "地上有水，比；先王以建万国，亲诸侯。", "亲近同道，慎选伙伴", "合作能带来支持，但关系必须建立在真诚和共同原则上。", "主动连接，确认共识", "迟疑观望，盲目依附"],
	[9, "小畜", 4, 0, "亨。密云不雨，自我西郊。", "风行天上，小畜；君子以懿文德。", "小步积蓄，暂缓突破", "力量尚不足以完成大跨越，持续改善细节会逐渐形成优势。", "完善细节，积少成多", "强求大成，轻视小事"],
	[10, "履", 0, 1, "履虎尾，不咥人，亨。", "上天下泽，履；君子以辨上下，定民志。", "谨慎履行，守礼避险", "环境存在风险，只要尊重边界、谨慎行事，仍可平稳通过。", "遵守规则，审慎表达", "挑战底线，轻率失礼"],
	[11, "泰", 7, 0, "小往大来，吉，亨。", "天地交，泰；后以财成天地之道，辅相天地之宜，以左右民。", "上下相通，顺势推进", "沟通顺畅、资源汇聚，是推进合作与扩大成果的好时机。", "把握窗口，促进协同", "安逸松懈，忽视变化"],
	[12, "否", 0, 7, "否之匪人，不利君子贞，大往小来。", "天地不交，否；君子以俭德辟难，不可荣以禄。", "闭塞不通，保存实力", "环境暂时不利，沟通和资源受阻，应减少消耗并等待转机。", "收敛守正，保护核心", "逆势逞强，追逐虚名"],
	[13, "同人", 0, 2, "同人于野，亨。利涉大川，利君子贞。", "天与火，同人；君子以类族辨物。", "求同存异，公开合作", "走出小圈子、连接不同的人，能促成更大的共同事业。", "坦诚协作，明确原则", "拉帮结派，排斥异见"],
	[14, "大有", 2, 0, "元亨。", "火在天上，大有；君子以遏恶扬善，顺天休命。", "资源丰盛，善用成果", "条件优越、成果可期，关键是公正分配并承担相应责任。", "分享资源，扬善止恶", "炫耀占有，放纵私欲"],
	[15, "谦", 7, 6, "亨，君子有终。", "地中有山，谦；君子以裒多益寡，称物平施。", "谦逊调节，有始有终", "降低姿态、平衡多寡，反而更容易获得支持并走到最后。", "谦让务实，平衡利益", "居功自傲，过度退让"],
	[16, "豫", 3, 7, "利建侯行师。", "雷出地奋，豫；先王以作乐崇德，殷荐之上帝，以配祖考。", "顺势发动，先做准备", "热情正在聚集，适合动员行动，但必须先有制度和预案。", "鼓舞团队，预先部署", "沉迷兴奋，盲目行动"],
	[17, "随", 1, 3, "元亨，利贞，无咎。", "泽中有雷，随；君子以向晦入宴息。", "顺时而动，适度休整", "跟随正确趋势并灵活调整会更顺利，也要懂得及时停下来恢复。", "择善而从，张弛有度", "盲从潮流，失去原则"],
	[18, "蛊", 6, 4, "元亨，利涉大川。先甲三日，后甲三日。", "山下有风，蛊；君子以振民育德。", "整顿积弊，先治根源", "旧问题已经影响发展，需要查清原因、修复系统，而非表面补救。", "复盘根因，果断整顿", "拖延遮掩，只治表象"],
	[19, "临", 7, 1, "元亨，利贞。至于八月有凶。", "泽上有地，临；君子以教思无穷，容保民无疆。", "主动临事，持续关怀", "影响力正在增长，应以长期耐心接近事务、培养他人。", "亲自了解，耐心教导", "控制欲强，盛极忘忧"],
	[20, "观", 4, 7, "盥而不荐，有孚颙若。", "风行地上，观；先王以省方观民设教。", "先观察，再作判断", "退一步看全局更有价值，既要审视他人，也要反观自己。", "收集信息，观察反馈", "急于表态，只看表面"],
	[21, "噬嗑", 2, 3, "亨，利用狱。", "雷电，噬嗑；先王以明罚敕法。", "清除障碍，赏罚分明", "问题需要被明确处理，规则清楚、执行果断才能恢复通畅。", "直面问题，依法处理", "含糊纵容，惩罚过度"],
	[22, "贲", 6, 2, "亨，小利有攸往。", "山下有火，贲；君子以明庶政，无敢折狱。", "文饰有度，内容为本", "适当表达和包装能改善沟通，但形式不能取代真实内容。", "优化呈现，充实内核", "华而不实，以貌取人"],
	[23, "剥", 6, 7, "不利有攸往。", "山附于地，剥；上以厚下安宅。", "局势剥落，停止扩张", "基础正在松动，此时不宜继续推进，应先保护底层结构。", "止损固本，照顾基础", "冒险前进，粉饰问题"],
	[24, "复", 7, 3, "亨。出入无疾，朋来无咎。反复其道，七日来复，利有攸往。", "雷在地中，复；先王以至日闭关，商旅不行，后不省方。", "转机初现，回归正轨", "低谷开始反转，适合恢复正确习惯，从小处重新启动。", "及时回头，稳步复苏", "操之过急，重蹈覆辙"],
	[25, "无妄", 0, 3, "元亨利贞。其匪正有眚，不利有攸往。", "天下雷行，物与无妄；先王以茂对时育万物。", "守真去妄，顺应规律", "以真诚和正当方式行动会更顺利，动机不正则容易招致麻烦。", "实事求是，顺势而为", "投机妄动，强求结果"],
	[26, "大畜", 6, 0, "利贞，不家食吉，利涉大川。", "天在山中，大畜；君子以多识前言往行，以畜其德。", "积蓄实力，担当大事", "学习、资源和能力正在累积，准备充分后可以承担更大挑战。", "储备能力，广纳经验", "急于表现，闭门自守"],
	[27, "颐", 6, 3, "贞吉。观颐，自求口实。", "山下有雷，颐；君子以慎言语，节饮食。", "谨言节食，自我养护", "需要审视自己靠什么获得滋养，也要留意语言和日常习惯。", "慎言自养，选择输入", "口无遮拦，贪多失度"],
	[28, "大过", 1, 4, "栋桡，利有攸往，亨。", "泽灭木，大过；君子以独立不惧，遁世无闷。", "压力过重，果断调整", "承载已经接近极限，必须改变结构并勇敢行动，避免整体失衡。", "分担压力，及时改革", "勉强硬撑，逃避责任"],
	[29, "坎", 5, 5, "习坎，有孚维心亨，行有尚。", "水洊至，习坎；君子以常德行，习教事。", "险阻反复，守住内心", "困难可能一再出现，可靠的原则、技能与习惯是渡险关键。", "保持诚信，反复训练", "侥幸冒险，自乱阵脚"],
	[30, "离", 2, 2, "利贞，亨。畜牝牛，吉。", "明两作，离；大人以继明照于四方。", "保持清明，依正而行", "局势需要持续辨明方向，借助稳定支持让光明得以延续。", "辨明是非，依托正道", "依附失度，炫耀聪明"],
	[31, "咸", 1, 6, "亨，利贞，取女吉。", "山上有泽，咸；君子以虚受人。", "真诚感应，开放交流", "彼此吸引和影响正在发生，保持真诚开放才能建立良性关系。", "倾听回应，尊重边界", "操控对方，冲动承诺"],
	[32, "恒", 3, 4, "亨，无咎，利贞，利有攸往。", "雷风，恒；君子以立不易方。", "持久有恒，稳定方向", "长期成果来自稳定原则与持续行动，不宜因短期波动频繁改变。", "建立节律，长期坚持", "朝令夕改，固执僵化"],
	[33, "遁", 0, 6, "亨，小利贞。", "天下有山，遁；君子以远小人，不恶而严。", "适时退让，远离消耗", "主动拉开距离不是失败，而是保存原则和力量的理性选择。", "体面退出，设置边界", "恋战纠缠，恶语相向"],
	[34, "大壮", 3, 0, "利贞。", "雷在天上，大壮；君子以非礼弗履。", "力量增长，克制使用", "实力正在增强，更需要守礼和自律，避免力量反过来伤人。", "正当行动，克制锋芒", "恃强凌弱，逞强冒进"],
	[35, "晋", 2, 7, "康侯用锡马蕃庶，昼日三接。", "明出地上，晋；君子以自昭明德。", "稳步晋升，自我照亮", "发展机会正在显现，展现真实能力并保持光明磊落会得到认可。", "主动展示，持续精进", "急功近利，依赖赏识"],
	[36, "明夷", 7, 2, "利艰贞。", "明入地中，明夷；君子以莅众，用晦而明。", "光明受伤，韬光守正", "环境不容坦率锋芒，应隐藏锐气、保护内在判断，等待改善。", "低调自保，内明外柔", "正面硬抗，自暴自弃"],
	[37, "家人", 4, 2, "利女贞。", "风自火出，家人；君子以言有物而行有恒。", "先安内部，言行有恒", "家庭或团队内部秩序决定外部表现，需要明确角色并以身作则。", "整顿内部，兑现承诺", "只求外功，言行不一"],
	[38, "睽", 2, 1, "小事吉。", "上火下泽，睽；君子以同而异。", "分歧明显，小事可成", "彼此立场不同，不必强求完全一致，先在小范围寻找交集。", "尊重差异，求小同", "强行统一，扩大矛盾"],
	[39, "蹇", 5, 6, "利西南，不利东北。利见大人，贞吉。", "山上有水，蹇；君子以反身修德。", "前路受阻，反求诸己", "外部条件艰难，调整方向、寻求能人并修正自身更为重要。", "绕开阻力，求助反省", "孤军深入，怨天尤人"],
	[40, "解", 3, 5, "利西南。无所往，其来复吉。有攸往，夙吉。", "雷雨作，解；君子以赦过宥罪。", "困局松动，尽快善后", "压力开始解除，应及时恢复秩序、处理遗留问题，不必继续纠缠。", "把握转机，宽缓善后", "拖延复发，穷追不舍"],
	[41, "损", 6, 1, "有孚，元吉，无咎可贞，利有攸往。曷之用？二簋可用享。", "山下有泽，损；君子以惩忿窒欲。", "适度减损，聚焦重要", "主动舍弃次要负担可以保护核心，真诚比排场更有价值。", "精简投入，控制欲望", "吝啬失信，损人利己"],
	[42, "益", 4, 3, "利有攸往，利涉大川。", "风雷，益；君子以见善则迁，有过则改。", "顺势增益，共享成长", "有利条件正在增加，帮助他人与修正自身会让收益持续扩大。", "见善即学，互利投入", "贪得无厌，只顾自己"],
	[43, "夬", 1, 0, "扬于王庭，孚号有厉。告自邑，不利即戎，利有攸往。", "泽上于天，夬；君子以施禄及下，居德则忌。", "果断决断，公开风险", "问题已到必须处理的节点，应坦诚表态，但不宜诉诸激烈手段。", "公开原则，坚定清除", "暴力硬攻，犹豫姑息"],
	[44, "姤", 0, 4, "女壮，勿用取女。", "天下有风，姤；后以施命诰四方。", "意外相遇，保持边界", "突然而来的机会或关系影响很强，需要先判断其长期后果。", "冷静辨别，明确边界", "被吸引牵制，仓促绑定"],
	[45, "萃", 1, 7, "亨。王假有庙。利见大人，亨利贞。用大牲吉，利有攸往。", "泽上于地，萃；君子以除戎器，戒不虞。", "汇聚众人，防范意外", "资源与人员正在聚集，适合建立共同中心，同时做好风险准备。", "凝聚共识，预备风险", "只图热闹，忽视隐患"],
	[46, "升", 7, 4, "元亨。用见大人，勿恤，南征吉。", "地中生木，升；君子以顺德，积小以高大。", "循序上升，积小成大", "成长来自长期累积和顺势推进，获得前辈支持会更加顺利。", "脚踏实地，寻求指引", "急于跳级，轻视基础"],
	[47, "困", 1, 5, "亨，贞，大人吉，无咎。有言不信。", "泽无水，困；君子以致命遂志。", "受阻守正，少说多做", "资源不足或沟通受阻时，反复解释未必被信任，应以行动守住志向。", "收敛锋芒，保存力量", "反复辩解，强行推进"],
	[48, "井", 5, 4, "改邑不改井，无丧无得，往来井井。汔至，亦未繘井，羸其瓶，凶。", "木上有水，井；君子以劳民劝相。", "维护根本，持续供给", "制度和公共资源比表面变化更重要，需要修缮长期依赖的基础。", "维护系统，促进互助", "半途而废，只顾索取"],
	[49, "革", 1, 2, "己日乃孚。元亨利贞，悔亡。", "泽中有火，革；君子以治历明时。", "变革时机，取得信任", "旧方式已经不合时宜，准备充分并获得信任后可以推动改变。", "明确理由，择时改革", "频繁折腾，仓促翻新"],
	[50, "鼎", 2, 4, "元吉，亨。", "木上有火，鼎；君子以正位凝命。", "建立新制，端正位置", "变革之后需要稳定新秩序，让人才、职责和资源各得其位。", "确立制度，稳固成果", "争位夺利，改革无终"],
	[51, "震", 3, 3, "亨。震来虩虩，笑言哑哑。震惊百里，不丧匕鬯。", "洊雷，震；君子以恐惧修省。", "震动来临，临危自省", "突发变化会带来不安，保持敬畏和秩序便能由惊转安。", "冷静应变，检查疏漏", "惊慌失措，麻木轻忽"],
	[52, "艮", 6, 6, "艮其背，不获其身。行其庭，不见其人。无咎。", "兼山，艮；君子以思不出其位。", "及时停止，安守本位", "知道何时停下与知道何时行动同样重要，先让心和边界稳定。", "停止越界，专注当下", "躁动妄行，封闭僵止"],
	[53, "渐", 4, 6, "女归吉，利贞。", "山上有木，渐；君子以居贤德善俗。", "循序渐进，关系成熟", "发展需要按阶段推进，稳固位置和信誉比追求速度更重要。", "依序成长，经营信誉", "跳过过程，急于定局"],
	[54, "归妹", 3, 1, "征凶，无攸利。", "泽上有雷，归妹；君子以永终知敝。", "关系失序，慎重承诺", "位置或时机不当，表面吸引难以支撑长期稳定，应看清后果。", "审视关系，预见终局", "冲动结合，勉强推进"],
	[55, "丰", 3, 2, "亨。王假之，勿忧，宜日中。", "雷电皆至，丰；君子以折狱致刑。", "成果丰盛，居盛思衰", "处于高峰时应充分行动，也要保持清醒，提前防范由盛转衰。", "把握当下，公开公正", "忧惧不前，骄奢松懈"],
	[56, "旅", 2, 6, "小亨。旅贞吉。", "山上有火，旅；君子以明慎用刑，而不留狱。", "身处异乡，谨慎自持", "环境陌生、根基有限，适合小步建立信任，不宜制造长期纠纷。", "入乡随俗，明慎行事", "张扬冒犯，久留争端"],
	[57, "巽", 4, 4, "小亨，利有攸往，利见大人。", "随风，巽；君子以申命行事。", "柔顺渗透，反复申明", "温和持续的影响比强迫更有效，但自身必须先有明确方向。", "耐心沟通，贯彻命令", "优柔寡断，随风摇摆"],
	[58, "兑", 1, 1, "亨，利贞。", "丽泽，兑；君子以朋友讲习。", "和悦交流，真诚互学", "开放沟通能增进关系与认知，愉悦必须建立在正当和真诚上。", "朋友讲习，坦诚表达", "讨好取悦，口舌失信"],
	[59, "涣", 4, 5, "亨。王假有庙，利涉大川，利贞。", "风行水上，涣；先王以享于帝立庙。", "疏散隔阂，重建共同体", "分散和疏离需要被化解，以共同目标重新连接人与资源。", "跨越隔阂，建立共识", "各自离散，逃避核心"],
	[60, "节", 5, 1, "亨。苦节不可贞。", "泽上有水，节；君子以制数度，议德行。", "建立节度，适可而止", "合理规则能保护自由和资源，但限制过苦便难以长期维持。", "设定尺度，节制有度", "苛刻压抑，毫无约束"],
	[61, "中孚", 4, 1, "豚鱼吉，利涉大川，利贞。", "泽上有风，中孚；君子以议狱缓死。", "诚信感通，内外一致", "真诚能够跨越隔阂并促成大事，判断和承诺都应发自内心。", "守信沟通，慎重判断", "虚假承诺，轻信表象"],
	[62, "小过", 3, 6, "亨，利贞。可小事，不可大事。飞鸟遗之音，不宜上宜下，大吉。", "山上有雷，小过；君子以行过乎恭，丧过乎哀，用过乎俭。", "小事可为，宜下不宜上", "当前适合把小事做得更周全，不宜追求宏大突破或过度张扬。", "谦恭谨慎，完善细节", "好高骛远，冒险逞强"],
	[63, "既济", 5, 2, "亨小，利贞。初吉终乱。", "水在火上，既济；君子以思患而预防之。", "事情已成，防患未然", "目标基本完成，但成功之后最容易松懈，细节失守会重新生乱。", "巩固成果，预防风险", "庆功松懈，随意改动"],
	[64, "未济", 2, 5, "亨。小狐汔济，濡其尾，无攸利。", "火在水上，未济；君子以慎辨物居方。", "尚未完成，谨慎渡越", "局面接近完成却仍有关键风险，辨清位置并坚持到最后。", "校准步骤，完成收尾", "临门急躁，提前庆祝"],
]


static func entry_from_value(value: int) -> HexagramEntry:
	for raw_entry in ENTRIES:
		var upper_index: int = raw_entry[2]
		var lower_index: int = raw_entry[3]
		var entry_value: int = TRIGRAM_VALUES[upper_index] | (TRIGRAM_VALUES[lower_index] << 3)
		if entry_value == value:
			return build_entry(raw_entry, entry_value)
	return null


static func trigram_statement(index: int) -> String:
	return TRIGRAM_NAMES[index] + "为" + TRIGRAM_ELEMENTS[index]


static func compass_position_from_trigram(index: int) -> int:
	return COMPASS_ORDER.find(index)


static func compass_angle_from_trigram(index: int) -> float:
	return -PI * 0.5 + TAU * float(compass_position_from_trigram(index)) / float(TRIGRAM_COUNT)


static func hexagram_ring_radius(short_side: float) -> float:
	return short_side * HEXAGRAM_RING_RADIUS_RATIO


static func orbit_trigram_width(short_side: float) -> float:
	return minf(ORBIT_TRIGRAM_MAX_WIDTH, short_side * ORBIT_TRIGRAM_WIDTH_RATIO)


static func orbit_label_gap(short_side: float) -> float:
	return minf(ORBIT_LABEL_MAX_GAP, short_side * ORBIT_LABEL_GAP_RATIO)


static func fitted_label_gap(short_side: float) -> float:
	var room := hexagram_inner_ring_radius(short_side) - short_side * ORBIT_RADIUS_RATIO
	return minf(orbit_label_gap(short_side), room - orbit_label_font_size(short_side) * 0.7)


static func orbit_label_font_size(short_side: float) -> int:
	return clampi(int(short_side * 0.035), 9, 36)


static func wheel_symbol_width(short_side: float) -> float:
	return minf(short_side * 0.029, 32.0)


static func wheel_line_gap(short_side: float) -> float:
	return clampf(short_side * 0.0055, 1.6, 5.5)


static func orbit_scale(short_side: float) -> float:
	return minf(short_side / 640.0, 1.0)


static func hexagram_ring_half_height(short_side: float) -> float:
	var line_gap := wheel_line_gap(short_side)
	var symbol_half_height := float(HEXAGRAM_LINE_COUNT - 1) * 0.5 * line_gap * HEXAGRAM_HIGHLIGHT_SCALE
	return symbol_half_height + clampf(short_side * 0.003, 2.5, 4.0)


static func hexagram_inner_ring_radius(short_side: float) -> float:
	return hexagram_ring_radius(short_side) - hexagram_ring_half_height(short_side)


static func hexagram_outer_ring_radius(short_side: float) -> float:
	return hexagram_ring_radius(short_side) + hexagram_ring_half_height(short_side)


static func fuxi_position_from_value(value: int) -> int:
	return HEXAGRAM_COUNT - 1 - value if value >= HEXAGRAM_HALF_COUNT else HEXAGRAM_HALF_COUNT + value


static func value_from_fuxi_position(pos: int) -> int:
	return HEXAGRAM_COUNT - 1 - pos if pos < HEXAGRAM_HALF_COUNT else pos - HEXAGRAM_HALF_COUNT


static func entry_from_number(number: int) -> HexagramEntry:
	if number < 1 or number > ENTRIES.size():
		return null
	var raw_entry: Array = ENTRIES[number - 1]
	var upper_index: int = raw_entry[2]
	var lower_index: int = raw_entry[3]
	var value: int = TRIGRAM_VALUES[upper_index] | (TRIGRAM_VALUES[lower_index] << 3)
	return build_entry(raw_entry, value)


static func build_entry(raw_entry: Array, value: int) -> HexagramEntry:
	var number: int = raw_entry[0]
	var name: String = raw_entry[1]
	var upper_index: int = raw_entry[2]
	var lower_index: int = raw_entry[3]
	var full_name := full_name_for(name, upper_index, lower_index)
	return HexagramEntry.new(number, value, name, full_name, String.chr(0x4DBF + number),
		TRIGRAM_NAMES[upper_index], TRIGRAM_ELEMENTS[upper_index], TRIGRAM_NAMES[lower_index],
		TRIGRAM_ELEMENTS[lower_index], raw_entry[4], raw_entry[5], raw_entry[6], raw_entry[7],
		raw_entry[8], raw_entry[9])


static func full_name_for(name: String, upper_index: int, lower_index: int) -> String:
	if upper_index == lower_index:
		return name + "为" + TRIGRAM_ELEMENTS[upper_index]
	return TRIGRAM_ELEMENTS[upper_index] + TRIGRAM_ELEMENTS[lower_index] + name
