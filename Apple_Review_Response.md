# Response to Apple App Review - JobPal 求职记

## Submission Information
- **Submission ID**: 4683736e-26de-41d9-aa44-a0b241dbfadc
- **Version**: 1.4.2
- **Review Date**: February 12, 2026
- **Guidelines**: 5.1.1(i) and 5.1.2(i) - Privacy - Data Collection and Use

---

## Response to Review Team

Dear App Review Team,

Thank you for your feedback regarding JobPal's compliance with Guidelines 5.1.1(i) and 5.1.2(i) concerning AI data sharing and user privacy.

We understand the concerns and take user privacy very seriously. We are committed to full transparency about how we collect, use, and share user data.

### CURRENT SITUATION

Our app uses **Alibaba Cloud Tongyi Qianwen (通义千问 / Qwen)** AI service to provide the following features:
- Resume optimization
- Job description parsing  
- Job-resume matching analysis
- Interview notification parsing
- AI career assistant chat

The data sent to the AI service includes:
- Resume text content
- Job description text
- Interview notification text
- Chat conversation history
- Career profile information (when relevant to the AI request)

### ACTIONS WE WILL TAKE

We will submit an updated version (1.4.3) within 3-5 business days that includes the following improvements:

#### 1. AI CONSENT DIALOG (First-time use)
Before any AI feature is used for the first time, we will display a consent dialog that:
- Clearly states what data will be sent (resume text, job descriptions, chat messages, etc.)
- Identifies the AI service provider by name: **Alibaba Cloud Tongyi Qianwen (阿里云通义千问)**
- Provides a link to Alibaba Cloud's privacy policy
- Explains that data is only sent when AI features are actively used
- Requires explicit user consent before proceeding
- Provides an option to decline and disable AI features entirely

#### 2. UPDATED PRIVACY POLICY
We have already updated our privacy policy (effective February 13, 2026) to include:
- Detailed section specifically about AI data processing
- Clear list of what data is sent to AI services
- Identification of AI service provider: Alibaba Cloud Tongyi Qianwen
- Explanation of data encryption (HTTPS) and usage restrictions
- Confirmation that per Alibaba Cloud's service agreement, user data is not used for model training
- Clear statement that data is only sent when users actively use AI features

#### 3. SETTINGS CONTROL
We will add an "AI Features" section in app settings that allows users to:
- View their current AI consent status
- Revoke AI consent at any time
- Toggle to enable/disable AI features
- View link to Alibaba Cloud's privacy policy
- See AI usage statistics (number of calls used)

#### 4. IN-APP DISCLOSURES
We will add clear indicators on AI feature screens:
- "Powered by Alibaba Cloud Tongyi Qianwen" label
- Information icon linking to data usage details
- Visual indicators when data will be sent to AI service

### PRIVACY POLICY UPDATES

Our updated privacy policy now clearly states:

**AI Service Provider (Alibaba Cloud Tongyi Qianwen)**:
- To provide AI features, the following data is sent to Alibaba Cloud Tongyi Qianwen (DashScope API):
  - AI conversation content and history
  - Resume text content
  - Job description text
  - Interview notification text
  - Job matching analysis requests
- Data transmission uses HTTPS encryption
- According to Alibaba Cloud's service agreement, your data will not be used for model training
- We only send relevant data when you use AI features; no data is sent if you don't use AI features

### IMPLEMENTATION TIMELINE

- **Day 1-2**: Implement AI consent dialog and settings controls
- **Day 3**: Internal testing and QA
- **Day 4**: Submit version 1.4.3 to App Store
- **Day 5**: Available for review

### ADDITIONAL INFORMATION

- Users can use the app's core features (job tracking, interview management, calendar) without ever enabling AI features
- AI features are opt-in only - users must explicitly consent before any data is sent
- Users can revoke consent and disable AI features at any time in settings
- All data transmission uses HTTPS encryption
- We do not store AI conversation content on our servers beyond the session duration

We believe these changes fully address the concerns raised in Guidelines 5.1.1(i) and 5.1.2(i) by:
1. ✅ Clearly disclosing what data is sent
2. ✅ Identifying who the data is sent to (Alibaba Cloud Tongyi Qianwen)
3. ✅ Obtaining user permission before sending data
4. ✅ Updating privacy policy with complete information

Please let us know if you need any clarification or have additional requirements.

Best regards,  
JobPal Development Team  
Contact: contact@stevyin.com

---

## 中文版本（供内部参考）

### 我们将采取的措施

1. **AI 功能首次使用同意弹窗**
   - 首次使用任何 AI 功能前显示同意对话框
   - 明确说明将发送什么数据（简历文本、职位描述、对话消息等）
   - 标识 AI 服务提供商：阿里云通义千问
   - 提供阿里云隐私政策链接
   - 说明仅在使用 AI 功能时才发送数据
   - 要求用户明确同意才能继续
   - 提供拒绝选项并完全禁用 AI 功能

2. **更新隐私政策**（已完成）
   - 添加 AI 数据处理专门章节
   - 清楚列出发送给 AI 服务的数据
   - 标识 AI 服务提供商：阿里云通义千问
   - 提供阿里云隐私政策链接
   - 说明数据加密和使用限制
   - 确认根据阿里云服务协议，用户数据不会用于模型训练

3. **设置中的控制选项**
   - 添加"AI 功能"设置部分
   - 允许用户查看和撤销 AI 同意
   - 提供开关来启用/禁用 AI 功能
   - 显示阿里云隐私政策链接
   - 显示 AI 使用统计

4. **应用内披露**
   - 在 AI 功能页面显示"由阿里云通义千问提供支持"
   - 信息图标链接到数据使用详情
   - 数据将发送到 AI 服务时的视觉指示器
