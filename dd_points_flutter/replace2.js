const fs = require('fs');
const path = require('path');
const file = path.join(__dirname, 'lib', 'pages', 'order_page.dart');
let content = fs.readFileSync(file, 'utf8');

content = content.replace("pluno: '', barcode: '', printCat: '', kitchenPrinter: ''", "description: '', subDepartmentId: 0, menuType: 0, departmentId: 0, barcode: ''");

fs.writeFileSync(file, content, 'utf8');
console.log('Replaced successfully');
