// Switches a shipped course between the player view and the developer tools through the real menu button.
const assert=require('node:assert/strict');
module.exports=async function developerTools(page,on,{touch=false}={}){
 const act=touch?'tap':'click',more=page.locator('#rider-playbar .pb-row [data-act=more]');
 await more[act]();await page.locator('#rider-playbar .pb-menu [data-act=dev]')[act]();
 await page.waitForFunction(on=>document.body.classList.contains('rider-player')!==on,on);
 if(await more.getAttribute('aria-expanded')==='true')await more[act]();
 assert.equal(await more.getAttribute('aria-expanded'),'false');
};
