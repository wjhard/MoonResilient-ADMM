from pathlib import Path
import json,sys,time
from playwright.sync_api import sync_playwright, expect
src=Path(sys.argv[1]).resolve()
with sync_playwright() as pw:
    browser=pw.chromium.launch()
    page=browser.new_page(viewport={'width':1440,'height':980})
    page.set_default_timeout(90000)
    page.context.set_offline(True)
    page.goto(src.as_uri())
    page.get_by_role('button',name='暂停',exact=True).click()
    inp=page.get_by_label('回放文件')
    def load(cfg):
        inp.set_input_files({'name':'sample.json','mimeType':'application/json','buffer':json.dumps({'config':cfg}).encode()})
        expect(page.locator('.notice')).to_contain_text('重算至第 '+str(cfg['steps'])+' 步')
    cfg={'scene':2,'n':33,'steps':561,'seed':42,'loss':0,'burst':False,'relay':True,'delay':0,'threshold':0.02,'heartbeat':5,'algorithm':2}
    load(cfg)
    print('industrial',page.locator('.state').first.inner_text())
    with page.expect_download() as info:
        page.get_by_role('button',name='导出 JSON',exact=True).click()
    f=json.loads(info.value.path().read_text(encoding='utf8'))['frames'][-1]
    print('kkt',f['kkt'],'engine',f['converged'],'balance',f['balance'])
    assert f['converged'] and f['kkt']>.001
    model={'nodes':[dict(a=0.15+i%7/20,b=(i%9)/5,lo=-1.4162352134556-i/7,hi=10.4177889134546+i/13,demand=4.112233445566+i/97)for i in range(100)],'edges':[dict(a=i,b=(i+k)%100)for k in (1,2,3)for i in range(100)]}
    cfg.update(scene=8,n=100,loss=0.1,delay=1,steps=2000,model=model)
    t=time.monotonic()
    load(cfg)
    print('full import seconds',round(time.monotonic()-t,2))
    with page.expect_download() as info:
        page.get_by_role('button',name='导出 JSON',exact=True).click()
    large=info.value.path()
    print('large',large.stat().st_size,'bytes')
    with page.expect_download() as info:
        page.get_by_role('button',name='保存回放',exact=True).click()
    print('compact', info.value.path().stat().st_size,'bytes')
    inp.set_input_files(large)
    expect(page.locator('.notice')).to_contain_text('文件超过')
    print(page.locator('.notice').inner_text())
    browser.close()
