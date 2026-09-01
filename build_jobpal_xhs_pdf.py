from reportlab.lib.pagesizes import A4
from reportlab.lib import colors
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.enums import TA_CENTER
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle, PageBreak, KeepTogether
from docx import Document
from xml.sax.saxutils import escape

SRC='/Users/stev/Desktop/JobPal_小红书内容与视觉规范_v1.0.docx'
OUT='/Users/stev/Desktop/JobPal_小红书内容与视觉规范_v1.0.pdf'
pdfmetrics.registerFont(TTFont('ArialUnicode', '/Library/Fonts/Arial Unicode.ttf'))
BLUE=colors.HexColor('#2F73F6'); DARK=colors.HexColor('#17366F'); SKY=colors.HexColor('#EAF4FF'); INK=colors.HexColor('#17233D'); GRAY=colors.HexColor('#667085')
styles=getSampleStyleSheet()
body=ParagraphStyle('BodyCN', parent=styles['BodyText'], fontName='ArialUnicode', fontSize=8.5, leading=14, textColor=INK, spaceAfter=6)
h1=ParagraphStyle('H1CN', parent=body, fontSize=16, leading=22, textColor=DARK, spaceBefore=14, spaceAfter=8)
h2=ParagraphStyle('H2CN', parent=body, fontSize=11, leading=16, textColor=BLUE, spaceBefore=10, spaceAfter=6)
small=ParagraphStyle('SmallCN', parent=body, fontSize=7.3, leading=10.2, spaceAfter=0)
cover_title=ParagraphStyle('CoverTitle', parent=body, fontSize=27, leading=36, alignment=TA_CENTER, textColor=DARK, spaceAfter=10)
cover_sub=ParagraphStyle('CoverSub', parent=body, fontSize=12, leading=18, alignment=TA_CENTER, textColor=GRAY, spaceAfter=18)
cover_kicker=ParagraphStyle('CoverKicker', parent=body, fontSize=12, leading=18, alignment=TA_CENTER, textColor=BLUE, spaceAfter=10)

def foot(canvas, doc):
    canvas.saveState(); canvas.setFont('ArialUnicode', 7); canvas.setFillColor(GRAY)
    canvas.drawRightString(A4[0]-16*mm, 11*mm, f'JobPal 小红书内容与视觉规范  |  {doc.page}')
    canvas.restoreState()
def P(txt, st=body): return Paragraph(escape(txt).replace('\n','<br/>'), st)

source=Document(SRC)
story=[]
story += [Spacer(1,52*mm), P('JOBPAL 求职记',cover_kicker), P('小红书内容与视觉规范',cover_title), P('V1.0｜用于运营、设计、投放与内容协作',cover_sub)]
cover=Table([[P('一句话方向：把 JobPal 做成“暖白底上的求职行动卡片”，让用户每次滑到封面，都能认出这是一个懂求职规则的可靠搭子。', body)]], colWidths=[170*mm])
cover.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,-1),SKY),('BOX',(0,0),(-1,-1),0,SKY),('LEFTPADDING',(0,0),(-1,-1),10),('RIGHTPADDING',(0,0),(-1,-1),10),('TOPPADDING',(0,0),(-1,-1),9),('BOTTOMPADDING',(0,0),(-1,-1),9)]))
story += [cover, Spacer(1,8*mm), P('适用范围：小红书封面、笔记图文、视频封面、主页陈列、活动海报与运营复盘。',cover_sub), PageBreak()]

for para in source.paragraphs:
    txt=para.text.strip()
    if not txt or txt in ('JOBPAL 求职记','小红书内容与视觉规范') or txt.startswith('V1.0｜') or txt.startswith('适用范围：'):
        continue
    if txt.startswith(('01｜','02｜','03｜','04｜','05｜','06｜','07｜','08｜','09｜','10｜','11｜','12｜','附录｜')):
        story.append(P(txt,h1))
    elif txt in ('标题公式','正文结构'):
        story.append(P(txt,h2))
    elif txt.startswith(('•','')):
        story.append(P('• '+txt.lstrip('• '),body))
    else:
        story.append(P(txt,body))
    # insert matching table after paragraph by sequential parse below is not possible here

# Rebuild document in original XML order so all tables appear close to their sections.
from docx.table import Table as DocxTable
from docx.text.paragraph import Paragraph as DocxParagraph
from docx.oxml.ns import qn
def iter_blocks(parent):
    body_el=parent.element.body
    for child in body_el.iterchildren():
        if child.tag == qn('w:p'): yield DocxParagraph(child,parent)
        elif child.tag == qn('w:tbl'): yield DocxTable(child,parent)

story=[]
story += [Spacer(1,52*mm), P('JOBPAL 求职记',cover_kicker), P('小红书内容与视觉规范',cover_title), P('V1.0｜用于运营、设计、投放与内容协作',cover_sub), cover, Spacer(1,8*mm), P('适用范围：小红书封面、笔记图文、视频封面、主页陈列、活动海报与运营复盘。',cover_sub), PageBreak()]
for block in iter_blocks(source):
    if isinstance(block, DocxParagraph):
        txt=block.text.strip()
        if not txt or txt in ('JOBPAL 求职记','小红书内容与视觉规范') or txt.startswith('V1.0｜') or txt.startswith('适用范围：') or txt.startswith('一句话方向：'): continue
        if txt.startswith(('01｜','02｜','03｜','04｜','05｜','06｜','07｜','08｜','09｜','10｜','11｜','12｜','附录｜')): story.append(P(txt,h1))
        elif txt in ('标题公式','正文结构'): story.append(P(txt,h2))
        else: story.append(P(txt,body))
    else:
        if any('一句话方向：' in c.text for row in block.rows for c in row.cells):
            continue
        data=[[P(c.text.strip(),small) for c in row.cells] for row in block.rows]
        if not data: continue
        n=len(data[0]); widths=[170*mm/n]*n
        t=Table(data,colWidths=widths,repeatRows=1,hAlign='LEFT')
        cmds=[('BACKGROUND',(0,0),(-1,0),BLUE),('TEXTCOLOR',(0,0),(-1,0),colors.white),('VALIGN',(0,0),(-1,-1),'MIDDLE'),('GRID',(0,0),(-1,-1),0.25,colors.HexColor('#D7E3FB')),('LEFTPADDING',(0,0),(-1,-1),5),('RIGHTPADDING',(0,0),(-1,-1),5),('TOPPADDING',(0,0),(-1,-1),4),('BOTTOMPADDING',(0,0),(-1,-1),4)]
        for r in range(1,len(data)):
            if r%2==0: cmds.append(('BACKGROUND',(0,r),(-1,r),colors.HexColor('#F5F8FF')))
        t.setStyle(TableStyle(cmds)); story += [t,Spacer(1,5*mm)]

doc=SimpleDocTemplate(OUT,pagesize=A4,leftMargin=20*mm,rightMargin=20*mm,topMargin=18*mm,bottomMargin=18*mm)
doc.build(story,onFirstPage=foot,onLaterPages=foot)
print(OUT)
