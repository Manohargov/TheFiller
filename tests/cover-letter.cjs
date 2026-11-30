const { chromium } = require('playwright');
const fs = require('node:fs');
const assert = require('node:assert/strict');
(async () => {
 const browser = await chromium.launch({headless:true,...(process.env.CHROME_PATH ? {executablePath:process.env.CHROME_PATH} : {})});
 try {
 const page = await browser.newPage();
 await page.setContent(`<form>
 <label>CV *<input id="cv" type="file"></label>
 <label>Cover Letter<input id="cover" type="file"></label>
 <label>Upload your photo<input id="photo" type="file"></label>
 <label>Upload your CV and cover letter<input id="both" type="file"></label>
 </form>`);
 await page.addScriptTag({content:fs.readFileSync('native/fill.js','utf8')});
 const profile=JSON.parse(fs.readFileSync('tests/fixtures/profile.json','utf8'));
 const resume={name:'resume.pdf',base64:Buffer.from('%PDF-1.4\n% synthetic test resume\n%%EOF').toString('base64')};
 const cover={name:'cover-letter.pdf',base64:Buffer.from('%PDF-1.4\n% synthetic test cover letter\n%%EOF').toString('base64')};
 const nameOf=id=>page.locator('#'+id).evaluate(e=>e.files[0]&&e.files[0].name);
 const countOf=id=>page.locator('#'+id).evaluate(e=>e.files.length);

 // Resume only: the letter input stays empty and nothing lands in a photo upload.
 const first=JSON.parse(await page.evaluate(({profile,resume})=>jobfiller(profile,resume),{profile,resume}));
 assert.equal(await countOf('cv'),1);
 assert.equal(await nameOf('cv'),'resume.pdf');
 assert.equal(await countOf('cover'),0);
 assert.equal(await countOf('photo'),0);
 // A single upload asking for both documents receives the CV, as before.
 assert.equal(await nameOf('both'),'resume.pdf');
 assert.equal(first.attached,2);

 // With a cover letter supplied, the letter input is filled and the CV is untouched.
 const second=JSON.parse(await page.evaluate(({profile,resume,cover})=>jobfiller(profile,resume,cover),{profile,resume,cover}));
 assert.equal(await countOf('cover'),1);
 assert.equal(await nameOf('cover'),'cover-letter.pdf');
 assert.equal(await nameOf('cv'),'resume.pdf');
 assert.equal(await nameOf('both'),'resume.pdf');
 assert.equal(await countOf('photo'),0);
 assert.equal(second.attached,1);
 assert.equal(second.preserved,2);

 // Repeating a fill attaches nothing twice.
 const repeat=JSON.parse(await page.evaluate(({profile,resume,cover})=>jobfiller(profile,resume,cover),{profile,resume,cover}));
 assert.equal(repeat.attached,0);
 assert.equal(repeat.preserved,3);
 console.log('PASS cover letter attaches to letter uploads only, never to photo uploads, and is idempotent.',{first,second,repeat});
 } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
