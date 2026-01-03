#!/usr/bin/env node

/**
 * 自动为所有页面添加深色模式支持
 * 使用方法: node apply_dark_mode.js
 */

const fs = require('fs');
const path = require('path');

// 颜色映射表
const colorMappings = [
  // 背景颜色
  { pattern: /backgroundColor\(['"]#F7F7F7['"]\)/g, replacement: 'backgroundColor(AppColors.BACKGROUND_SECONDARY)' },
  { pattern: /backgroundColor\(['"]#F2F2F7['"]\)/g, replacement: 'backgroundColor(AppColors.BACKGROUND_SECONDARY)' },
  { pattern: /backgroundColor\(['"]#FFFFFF['"]\)/g, replacement: 'backgroundColor(AppColors.BACKGROUND_CARD)' },
  { pattern: /backgroundColor\(['"]#F5F5F7['"]\)/g, replacement: 'backgroundColor(AppColors.BUTTON_SECONDARY)' },
  { pattern: /backgroundColor\(['"]#F5F5F5['"]\)/g, replacement: 'backgroundColor(AppColors.BACKGROUND_TERTIARY)' },
  { pattern: /backgroundColor\(['"]#E5E5EA['"]\)/g, replacement: 'backgroundColor(AppColors.BACKGROUND_TERTIARY)' },
  
  // 文本颜色
  { pattern: /fontColor\(['"]#000000['"]\)/g, replacement: 'fontColor(AppColors.TEXT_PRIMARY)' },
  { pattern: /fontColor\(['"]#666666['"]\)/g, replacement: 'fontColor(AppColors.TEXT_SECONDARY)' },
  { pattern: /fontColor\(['"]#8E8E93['"]\)/g, replacement: 'fontColor(AppColors.TEXT_SECONDARY)' },
  { pattern: /fontColor\(['"]#999999['"]\)/g, replacement: 'fontColor(AppColors.TEXT_TERTIARY)' },
  { pattern: /fontColor\(['"]#757575['"]\)/g, replacement: 'fontColor(AppColors.TEXT_TERTIARY)' },
  { pattern: /fontColor\(['"]#CCCCCC['"]\)/g, replacement: 'fontColor(AppColors.TEXT_TERTIARY)' },
  
  // 分隔线和边框
  { pattern: /\.color\(['"]#E5E5E5['"]\)/g, replacement: '.color(AppColors.SEPARATOR)' },
  { pattern: /\.color\(['"]#F0F0F0['"]\)/g, replacement: '.color(AppColors.SEPARATOR)' },
  { pattern: /\.color\(['"]#C6C6C8['"]\)/g, replacement: '.color(AppColors.SEPARATOR)' },
  { pattern: /\.color\(['"]#D1D1D6['"]\)/g, replacement: '.color(AppColors.BORDER)' },
  { pattern: /\.color\(['"]#C7C7CC['"]\)/g, replacement: '.color(AppColors.BORDER)' },
];

// 需要处理的目录
const pagesDir = path.join(__dirname, 'entry/src/main/ets/pages');

// 递归获取所有 .ets 文件
function getAllEtsFiles(dir) {
  const files = [];
  const items = fs.readdirSync(dir);
  
  for (const item of items) {
    const fullPath = path.join(dir, item);
    const stat = fs.statSync(fullPath);
    
    if (stat.isDirectory()) {
      files.push(...getAllEtsFiles(fullPath));
    } else if (item.endsWith('.ets')) {
      files.push(fullPath);
    }
  }
  
  return files;
}

// 检查文件是否已导入 AppColors
function hasAppColorsImport(content) {
  return /import\s+{[^}]*AppColors[^}]*}\s+from\s+['"][^'"]*constants\/Colors['"]/.test(content);
}

// 添加 AppColors 导入
function addAppColorsImport(content, filePath) {
  // 计算相对路径深度
  const relativePath = path.relative(pagesDir, filePath);
  const depth = relativePath.split(path.sep).length - 1;
  const importPath = '../'.repeat(depth + 1) + 'constants/Colors';
  
  // 在第一个 import 语句后添加
  const importRegex = /(import\s+{[^}]+}\s+from\s+['"][^'"]+['"];?\s*\n)/;
  const match = content.match(importRegex);
  
  if (match) {
    const insertPos = match.index + match[0].length;
    const importStatement = `import { AppColors } from '${importPath}';\n`;
    return content.slice(0, insertPos) + importStatement + content.slice(insertPos);
  }
  
  // 如果没有找到 import，在文件开头添加
  return `import { AppColors } from '${importPath}';\n\n` + content;
}

// 添加主题监听
function addThemeListener(content) {
  // 检查是否已有 themeVersion
  if (/themeVersion/.test(content)) {
    return content;
  }
  
  // 查找 @Entry 和 @Component 之间的位置
  const structRegex = /(@Entry\s+@Component\s+struct\s+\w+\s*{)/;
  const match = content.match(structRegex);
  
  if (match) {
    const insertPos = match.index + match[0].length;
    const themeListener = `\n  @StorageLink('themeVersion') @Watch('onThemeChange') themeVersion: number = 0;\n`;
    
    // 同时添加 onThemeChange 方法
    // 查找第一个方法定义的位置
    const methodRegex = /\n\s+(aboutToAppear|onPageShow|build)\s*\(/;
    const methodMatch = content.slice(insertPos).match(methodRegex);
    
    if (methodMatch) {
      const methodInsertPos = insertPos + methodMatch.index;
      const onThemeChangeMethod = `\n  onThemeChange(): void {\n    // 主题变化时自动刷新UI\n  }\n`;
      
      return content.slice(0, insertPos) + themeListener + 
             content.slice(insertPos, methodInsertPos) + onThemeChangeMethod +
             content.slice(methodInsertPos);
    }
    
    return content.slice(0, insertPos) + themeListener + content.slice(insertPos);
  }
  
  return content;
}

// 处理单个文件
function processFile(filePath) {
  console.log(`Processing: ${filePath}`);
  
  let content = fs.readFileSync(filePath, 'utf8');
  let modified = false;
  
  // 1. 添加 AppColors 导入（如果需要）
  if (!hasAppColorsImport(content)) {
    content = addAppColorsImport(content, filePath);
    modified = true;
  }
  
  // 2. 替换颜色
  for (const { pattern, replacement } of colorMappings) {
    if (pattern.test(content)) {
      content = content.replace(pattern, replacement);
      modified = true;
    }
  }
  
  // 3. 添加主题监听（如果是 @Entry 组件）
  if (/@Entry/.test(content)) {
    const newContent = addThemeListener(content);
    if (newContent !== content) {
      content = newContent;
      modified = true;
    }
  }
  
  // 4. 保存文件
  if (modified) {
    fs.writeFileSync(filePath, content, 'utf8');
    console.log(`  ✓ Updated`);
    return true;
  } else {
    console.log(`  - No changes needed`);
    return false;
  }
}

// 主函数
function main() {
  console.log('Starting dark mode implementation...\n');
  
  const files = getAllEtsFiles(pagesDir);
  console.log(`Found ${files.length} .ets files\n`);
  
  let updatedCount = 0;
  
  for (const file of files) {
    if (processFile(file)) {
      updatedCount++;
    }
  }
  
  console.log(`\n✓ Completed! Updated ${updatedCount} files.`);
  console.log('\nNext steps:');
  console.log('1. Review the changes');
  console.log('2. Test in both light and dark modes');
  console.log('3. Check DARK_MODE_IMPLEMENTATION.md for details');
}

// 运行
main();
