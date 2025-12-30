#!/usr/bin/env node

/**
 * 修复剩余的硬编码颜色
 */

const fs = require('fs');
const path = require('path');

// 额外的颜色映射
const additionalMappings = [
  { pattern: /fontColor\(['"]#333333['"]\)/g, replacement: 'fontColor(AppColors.TEXT_PRIMARY)' },
  { pattern: /fontColor\(['"]#1A1A1A['"]\)/g, replacement: 'fontColor(AppColors.TEXT_PRIMARY)' },
  { pattern: /fontColor\(['"]#444444['"]\)/g, replacement: 'fontColor(AppColors.TEXT_SECONDARY)' },
  { pattern: /fontColor\(['"]#555555['"]\)/g, replacement: 'fontColor(AppColors.TEXT_SECONDARY)' },
  { pattern: /fontColor\(['"]#888888['"]\)/g, replacement: 'fontColor(AppColors.TEXT_TERTIARY)' },
  { pattern: /fontColor\(['"]#C7C7CC['"]\)/g, replacement: 'fontColor(AppColors.TEXT_TERTIARY)' },
  { pattern: /fontColor\(['"]#C0C0C0['"]\)/g, replacement: 'fontColor(AppColors.TEXT_TERTIARY)' },
  { pattern: /backgroundColor\(['"]#EEEEEE['"]\)/g, replacement: 'backgroundColor(AppColors.BACKGROUND_TERTIARY)' },
  { pattern: /backgroundColor\(['"]#F0F0F0['"]\)/g, replacement: 'backgroundColor(AppColors.BACKGROUND_TERTIARY)' },
  { pattern: /\.color\(['"]#E5E5E5['"]\)/g, replacement: '.color(AppColors.SEPARATOR)' },
];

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

function processFile(filePath) {
  console.log(`Processing: ${filePath}`);
  
  let content = fs.readFileSync(filePath, 'utf8');
  let modified = false;
  
  for (const { pattern, replacement } of additionalMappings) {
    if (pattern.test(content)) {
      content = content.replace(pattern, replacement);
      modified = true;
    }
  }
  
  if (modified) {
    fs.writeFileSync(filePath, content, 'utf8');
    console.log(`  ✓ Updated`);
    return true;
  } else {
    console.log(`  - No changes needed`);
    return false;
  }
}

function main() {
  console.log('Fixing remaining hardcoded colors...\n');
  
  const pagesDir = path.join(__dirname, 'entry/src/main/ets/pages');
  const files = getAllEtsFiles(pagesDir);
  
  let updatedCount = 0;
  
  for (const file of files) {
    if (processFile(file)) {
      updatedCount++;
    }
  }
  
  console.log(`\n✓ Completed! Updated ${updatedCount} files.`);
}

main();
