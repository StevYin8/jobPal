from docx import Document
from docx.shared import Inches, Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.section import WD_SECTION
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_CELL_VERTICAL_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.enum.style import WD_STYLE_TYPE

OUT = '/Users/stev/Desktop/JobPal_小红书内容与视觉规范_v1.0.docx'
BLUE = '2F73F6'; DARK = '17366F'; PAPER = 'FAF8F3'; SKY = 'EAF4FF'; ORANGE = 'FFAD32'; INK = '17233D'; GRAY = '667085'

def shade(cell, fill):
    tcPr = cell._tc.get_or_add_tcPr(); shd = OxmlElement('w:shd'); shd.set(qn('w:fill'), fill); tcPr.append(shd)
def cell_margin(cell, top=100, start=140, bottom=100, end=140):
    tc = cell._tc; tcPr = tc.get_or_add_tcPr(); mar = tcPr.first_child_found_in('w:tcMar')
    if mar is None: mar = OxmlElement('w:tcMar'); tcPr.append(mar)
    for side, val in [('top',top),('start',start),('bottom',bottom),('end',end)]:
        x = mar.find(qn('w:'+side))
        if x is None: x = OxmlElement('w:'+side); mar.append(x)
        x.set(qn('w:w'), str(val)); x.set(qn('w:type'),'dxa')
def set_width(cell, dxa):
    tcPr=cell._tc.get_or_add_tcPr(); tcW=tcPr.find(qn('w:tcW'))
    if tcW is None: tcW=OxmlElement('w:tcW'); tcPr.append(tcW)
    tcW.set(qn('w:w'),str(dxa)); tcW.set(qn('w:type'),'dxa')
def set_font(run, size=10.5, color=INK, bold=False):
    run.font.name='Arial Unicode MS'
    for key in ('ascii', 'hAnsi', 'eastAsia', 'cs'):
        run._element.rPr.rFonts.set(qn('w:'+key),'Arial Unicode MS')
    run.font.size=Pt(size); run.font.color.rgb=RGBColor.from_string(color); run.bold=bold
def add_text(p, text, **kw):
    r=p.add_run(text); set_font(r, **kw); return r
def add_para(doc, text='', size=10.5, color=INK, bold=False, after=6, before=0, align=None):
    p=doc.add_paragraph(); pf=p.paragraph_format; pf.space_before=Pt(before); pf.space_after=Pt(after); pf.line_spacing=1.25
    if align is not None: p.alignment=align
    add_text(p,text,size=size,color=color,bold=bold); return p
def heading(doc, text, level=1):
    sizes={1:17,2:13,3:11.5}; colors={1:DARK,2:BLUE,3:DARK}
    p=doc.add_paragraph(); p.paragraph_format.space_before=Pt(16 if level==1 else 11); p.paragraph_format.space_after=Pt(7)
    p.paragraph_format.keep_with_next=True; add_text(p,text,size=sizes[level],color=colors[level],bold=True); return p
def bullets(doc, items):
    for item in items:
        p=doc.add_paragraph(style='List Bullet'); p.paragraph_format.space_after=Pt(3); p.paragraph_format.line_spacing=1.2
        add_text(p,item,size=10.2)
def numbered(doc, items):
    for item in items:
        p=doc.add_paragraph(style='List Number'); p.paragraph_format.space_after=Pt(4); p.paragraph_format.line_spacing=1.2
        add_text(p,item,size=10.2)
def table(doc, headers, rows, widths):
    t=doc.add_table(rows=1, cols=len(headers)); t.alignment=WD_TABLE_ALIGNMENT.LEFT; t.autofit=False
    for i,h in enumerate(headers):
        c=t.rows[0].cells[i]; set_width(c,widths[i]); shade(c,BLUE); cell_margin(c); c.vertical_alignment=WD_CELL_VERTICAL_ALIGNMENT.CENTER
        p=c.paragraphs[0]; p.paragraph_format.space_after=Pt(0); add_text(p,h,size=9.5,color='FFFFFF',bold=True)
    for ridx,row in enumerate(rows):
        cells=t.add_row().cells
        for i,val in enumerate(row):
            c=cells[i]; set_width(c,widths[i]); cell_margin(c); c.vertical_alignment=WD_CELL_VERTICAL_ALIGNMENT.CENTER
            if ridx%2==1: shade(c,'F5F8FF')
            p=c.paragraphs[0]; p.paragraph_format.space_after=Pt(0); p.paragraph_format.line_spacing=1.15; add_text(p,val,size=9.2)
    doc.add_paragraph().paragraph_format.space_after=Pt(2)
def callout(doc, label, text):
    t=doc.add_table(rows=1, cols=1); t.autofit=False; c=t.cell(0,0); set_width(c,9360); shade(c,SKY); cell_margin(c,150,180,150,180)
    p=c.paragraphs[0]; p.paragraph_format.space_after=Pt(0); add_text(p,label+'  ',size=10,color=BLUE,bold=True); add_text(p,text,size=10,color=INK)
    doc.add_paragraph().paragraph_format.space_after=Pt(1)
def page_number(section):
    p=section.footer.paragraphs[0]; p.alignment=WD_ALIGN_PARAGRAPH.RIGHT
    add_text(p,'JobPal 小红书内容与视觉规范  |  ',size=8.5,color=GRAY)
    fld=OxmlElement('w:fldSimple'); fld.set(qn('w:instr'),'PAGE'); p._p.append(fld)

doc=Document(); sec=doc.sections[0]; sec.top_margin=Inches(.75); sec.bottom_margin=Inches(.7); sec.left_margin=Inches(.78); sec.right_margin=Inches(.78); sec.header_distance=Inches(.3); sec.footer_distance=Inches(.35); page_number(sec)
styles=doc.styles; normal=styles['Normal']; normal.font.name='Arial Unicode MS'
for _key in ('ascii', 'hAnsi', 'eastAsia', 'cs'):
    normal._element.rPr.rFonts.set(qn('w:'+_key),'Arial Unicode MS')
normal.font.size=Pt(10.5)

# Cover
for _ in range(5): add_para(doc,'',after=4)
add_para(doc,'JOBPAL 求职记',size=12,color=BLUE,bold=True,align=WD_ALIGN_PARAGRAPH.CENTER,after=12)
add_para(doc,'小红书内容与视觉规范',size=28,color=DARK,bold=True,align=WD_ALIGN_PARAGRAPH.CENTER,after=8)
add_para(doc,'V1.0｜用于运营、设计、投放与内容协作',size=12,color=GRAY,align=WD_ALIGN_PARAGRAPH.CENTER,after=24)
callout(doc,'一句话方向','把 JobPal 做成“暖白底上的求职行动卡片”，让用户每次滑到封面，都能认出这是一个懂求职规则的可靠搭子。')
add_para(doc,'适用范围：小红书封面、笔记图文、视频封面、主页陈列、活动海报与运营复盘。',size=10,color=GRAY,align=WD_ALIGN_PARAGRAPH.CENTER,after=8)
doc.add_page_break()

heading(doc,'01｜品牌内容定位',1)
add_para(doc,'JobPal 不应表现成“又一个招聘信息工具”，而应被用户感知为：在投递、简历、面试和求职决策中，帮我少走弯路、马上能行动的求职搭子。')
table(doc,['项目','规范'],[
['核心承诺','帮 0–5 年职场人把求职信息变成下一步行动。'],
['目标读者','应届生、毕业 1–5 年的求职/转岗人群，特别是被信息差、简历和投递管理困住的人。'],
['人格','懂招聘、讲人话、有判断，不端着，也不贩卖焦虑。'],
['内容感受','用户看完应获得“我知道现在该做什么”，而不是只觉得被激励。'],
['记忆句','JobPal，管好每一次投递。']
],[1600,7760])
heading(doc,'02｜内容表达原则',1)
numbered(doc,['先给结论，后解释原因。封面与首屏不铺背景。','一篇只解决一个问题。不要把“简历、投递、面试”塞进同一条。','给可复制的动作、模板、对比或示例，少给空泛建议。','用“你”说话，像熟悉求职规则的朋友，不像官方公告。','产品只作为解决方案出现，不抢走用户问题的主角位置。'])
callout(doc,'判断标准','用户不点开，也能从封面知道“这条和我有什么关系”；点开后 15 秒内，能拿到一个可执行动作。')

heading(doc,'03｜视觉总原则',1)
add_para(doc,'参考账号统一感的关键并不是“每张都很可爱”，而是重复使用同一套颜色、版式、图形资产和信息密度。JobPal 应建立自己的“求职行动卡片”资产，不复制任何猫咪、插画角色或对方版式。')
table(doc,['必须统一','执行要求'],[
['色彩比例','暖白为大底，品牌蓝为主识别，橙黄只做行动强调。'],
['标题层级','每张封面仅一个最大结论，标题不超过 2 行。'],
['品牌锚点','左上固定 JobPal 标识与栏目标签，右下固定轻量账号标识。'],
['主视觉','一张只选一个：手机、简历纸、清单、对话气泡或真人场景。'],
['图形语言','圆角行动卡、勾选、进度条、便签、文件页、箭头。']
],[1700,7660])

heading(doc,'04｜色彩与排版规范',1)
table(doc,['角色','色值','使用规则'],[
['纸张暖白','#FAF8F3','60–70% 背景，建立轻松、可停留的阅读感。'],
['JobPal 主蓝','#2F73F6','20–25%，标题、卡片、进度与品牌识别。'],
['深蓝墨色','#17366F','正文、主标题、严肃信息。避免用纯黑制造压迫感。'],
['行动橙黄','#FFAD32','≤5%，仅用于关键词下划线、数字、箭头、CTA。'],
['浅蓝雾面','#EAF4FF','信息卡底、页面分区、辅助层级。'],
['警示红','#E5484D','仅用于“错误/避坑/停止”。不可与橙黄一起抢焦点。']
],[1650,1300,6410])
bullets(doc,['字体优先：阿里巴巴普惠体 3.0 / MiSans。标题用 Heavy 或 Semibold，正文用 Regular。','标题字号需明显大于信息文字，封面标题建议 80–120 px（按 1242×1660 尺寸）。','正文每行不超过 16 个汉字，避免挤满整张。','标题用深蓝或主蓝，橙黄只高亮 1–3 个词或一个数字。','避免：彩虹色标题、纯黑粗体大字、渐变按钮、四处散落的装饰箭头。'])

heading(doc,'05｜固定封面骨架',1)
add_para(doc,'所有 3:4 封面按下列区域搭建。活动封面也要保留品牌锚点，不能另起一套视觉体系。')
table(doc,['区域','位置与内容','约束'],[
['A. 品牌锚点','左上：JobPal logo + 栏目标签，如“简历拆解局”。','占高不超过画面 10%，固定位置。'],
['B. 核心结论','上半部：一句大标题，先结论后对象。','6–14 个汉字，最多两行。'],
['C. 证据/利益点','标题下：一行小字或 1–3 个关键词。','不解释完整方法。'],
['D. 主视觉','中下部：手机、简历、清单或场景图。','只保留一个主角。'],
['E. 行动符号','右侧或底部：勾、进度、箭头、便签。','橙黄只能出现在这里或标题高亮。'],
['F. 账号尾签','右下：JobPal 求职记。','小且稳定，不压内容。']
],[1650,3100,4610])
callout(doc,'留白规则','四边安全区至少 64 px。重要文字不得贴边，底部为小红书 UI 留出至少 120 px 安全距离。')

heading(doc,'06｜四大栏目与模板',1)
table(doc,['栏目','视觉模板','内容范围','标题示例'],[
['投递前先看','蓝色清单卡 + 勾选/岗位卡','JD 判断、公司筛选、投递节奏、求职避坑','这份 JD，先别急着投'],
['简历拆解局','暖白简历纸 + 蓝色批注','项目经历、STAR、措辞替换、作品集','讲项目经历，别先讲背景'],
['面试不白答','对话气泡 + 便签/回答结构','高频题、反问、表达框架、复盘','“为什么是你”，这样答'],
['JobPal 实战','手机界面 + 进度条/数据卡','产品用法、真实场景、用户反馈、更新','投 30 份简历，别再靠脑子记']
],[1500,2150,2650,3060])
add_para(doc,'建议比例：投递/简历/面试干货 60%，场景共鸣与案例 25%，产品功能与活动 15%。当产品内容过多，账号会变成公告栏；当方法论不够，用户也不会相信工具真的懂自己。',size=10.2)

heading(doc,'07｜标题与笔记正文规范',1)
heading(doc,'标题公式',2)
table(doc,['类型','公式','示例'],[
['反常识','别再 X，先做 Y','别先投岗位，先看这 3 行 JD'],
['直给结果','把 X 写成这样，Y 才会看下去','项目经历写成这样，HR 才会看下去'],
['场景共鸣','X 的人，最容易卡在 Y','投了没回复的人，先查这 4 个地方'],
['清单承诺','X 前，先完成 N 件事','秋招前，先完成这 5 件事'],
['错误纠正','X 不是 Y，而是 Z','简历没回复，不一定是能力不够']
],[1550,3000,4810])
heading(doc,'正文结构',2)
numbered(doc,['开头 1–2 句：说出读者正在经历的具体卡点，并给出判断。','主体：用“问题 → 原因 → 3 个动作/示例”的顺序，不超过 5 个信息块。','结尾：一个低压力 CTA，例如“收藏这张，改简历时对照”。','评论区：补一个模板、反例或提问，推动用户留下自己的求职场景。'])
callout(doc,'禁止用语','避免“重磅上线、赋能、全新升级、求职神器、包上岸、100% 通过”。这类词既像广告，也会损害可信度。')

heading(doc,'08｜内容页与图文节奏',1)
table(doc,['页码','职责','内容形式'],[
['第 1 页','让人停下来','结论型封面，不塞方法。'],
['第 2 页','确认问题','一个真实场景或常见误区。'],
['第 3–5 页','给方法','每页一个动作，一页不超过三点。'],
['第 6 页','给示例','错误/正确对比，或可截图保存的模板。'],
['最后 1 页','收束行动','一句总结 + 收藏/评论/试用 CTA。']
],[1100,2200,6060])
bullets(doc,['正文图统一用暖白底与浅蓝信息卡，不能每页换一套配色。','截图必须放入统一的圆角手机或浏览器容器，不直接裸贴。','一条图文建议 6–8 页。只有一个强结论时，宁可做短，不要凑满。','人物或办公场景可用作“共鸣帖”，但需用品牌蓝卡片或尾签把它拉回 JobPal。'])

heading(doc,'09｜产品内容的正确写法',1)
add_para(doc,'产品内容从“功能说明”改成“问题解决”。用户不是来了解功能列表，而是想把眼前混乱的求职过程变得可控。')
table(doc,['不要这样写','改成这样写'],[
['JobPal 网页版上线啦','找工作，别再被信息差淘汰'],
['支持职位搜索与投递管理','这 89 个岗位，怎么快速筛出值得投的？'],
['新增简历管理功能','投出去的简历，终于不用靠脑子记'],
['欢迎体验我们的 AI 求职功能','收到面试前，用这张清单补齐信息']
],[4680,4680])
callout(doc,'产品露出比例','封面上产品 UI 占画面 25–45% 即可。先把用户问题讲清楚，再让 UI 成为可信的“解决证据”。')

heading(doc,'10｜主页陈列与 3×3 排布',1)
add_para(doc,'下一阶段连续发布 9 条，先建立主页的视觉秩序。不同栏目可以轮换，但封面骨架、色彩比例和尾签不变。')
table(doc,['第 1 列','第 2 列','第 3 列'],[
['投递前先看｜清单','简历拆解局｜批注','面试不白答｜气泡'],
['投递前先看｜清单','JobPal 实战｜手机','简历拆解局｜批注'],
['面试不白答｜气泡','投递前先看｜清单','用户故事｜场景照片']
],[3120,3120,3120])
bullets(doc,['置顶 1：账号解决什么问题，“求职每一步都有下一步”。','置顶 2：一条最强的简历/项目经历内容，用来证明专业度。','置顶 3：JobPal 如何帮助管理投递，用来承接产品转化。','同一周内避免连续三条产品公告，也避免连续三张密集手机截图。'])

heading(doc,'11｜发布前检查清单',1)
table(doc,['检查项','通过标准'],[
['品牌识别','左上有 logo + 栏目标签，右下有尾签。'],
['色彩','暖白/蓝/深蓝/橙黄在规范比例内，无无意义渐变和彩虹色。'],
['标题','一句话能说明读者收益；不超过两行；高亮不超过 3 个词。'],
['信息密度','封面只有一个主结论和一个主视觉。'],
['可读性','手机缩略图下仍能读清主标题；文字不贴边。'],
['内容价值','读者至少能带走一个可执行动作、例句或判断标准。'],
['产品露出','功能是解决方案而非主角，未夸大效果或做结果承诺。'],
['CTA','结尾只要求一个动作：收藏、评论、关注或试用。']
],[1900,7460])

heading(doc,'12｜首批 12 条选题库',1)
table(doc,['栏目','封面标题','核心交付'],[
['投递前先看','这份 JD，先别急着投','用 3 行要求判断岗位是否值得投。'],
['简历拆解局','讲项目经历，别先讲背景','项目描述的“动作—结果—再补背景”模板。'],
['面试不白答','“为什么是你”，这样答','30 秒回答结构与错误示例。'],
['投递前先看','投了没回复，先查这 4 个地方','投递节奏、关键词和简历版本检查表。'],
['JobPal 实战','投 30 份简历，别再靠脑子记','展示投递记录和复盘的实际场景。'],
['简历拆解局','没有实习，也能写出项目成果','校园/个人项目的成果化写法。'],
['面试不白答','面试结束前，反问这 3 句','反问模板与适用场景。'],
['投递前先看','秋招不是 9 月才开始','提前准备的 5 项行动清单。'],
['简历拆解局','这 3 个词，正在拉低你的简历','空泛动词替换示例。'],
['JobPal 实战','职位太多时，怎么筛出最该投的','岗位收藏与优先级方法。'],
['面试不白答','空窗期怎么说，才不心虚','真实、简短且有行动感的表达框架。'],
['用户故事','她不是投得少，是没做投递复盘','用户场景 + 方法改变前后。']
],[1500,3900,3960])

heading(doc,'附录｜团队协作分工',1)
table(doc,['角色','交付物','完成定义'],[
['运营','选题卡、标题、正文、评论区补充','明确目标读者、单一问题、行动 CTA。'],
['设计','封面、内容页、模板组件','按固定骨架与色彩规范输出，可缩略图识别。'],
['产品','功能事实、截图、用户场景','提供真实可验证的能力与边界，不写空话。'],
['负责人','发布审核、数据复盘、模板更新','每两周复盘点击、收藏、关注和转化，迭代标题与栏目。']
],[1200,3700,4460])
callout(doc,'版本迭代','V1.0 先连续执行 9–12 条。之后用“封面点击率、收藏率、主页访问转粉、产品点击”决定保留哪些模板。不要因为某一条数据差，就丢掉整套视觉系统。')

doc.save(OUT)
print(OUT)
