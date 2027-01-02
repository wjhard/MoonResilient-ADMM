"""Exercise the built SPA on loopback with a fresh Chromium profile."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import sys
from threading import Thread
from playwright.sync_api import sync_playwright, expect

ROOT = Path(__file__).resolve().parents[1]
assert (ROOT / 'dist/index.html').exists(), "Run npm run build first"
server = ThreadingHTTPServer(('127.0.0.1', 0), partial(SimpleHTTPRequestHandler, directory=ROOT / 'dist'))
Thread(target=server.serve_forever, daemon=True).start()

with sync_playwright() as p:
    browser = p.chromium.launch()
    page = browser.new_page(viewport={'width':1440,'height':1000})
    errors = []
    page.on('pageerror', lambda e: errors.append(str(e)))
    page.on('console',lambda m: errors.append(m.text) if m.type=='error' else None)
    page.set_default_timeout(4000)
    page.goto(f'http://127.0.0.1:{server.server_port}')
    page.evaluate('document.fonts.ready')

    def click(text):
        page.get_by_role('button',name=text,exact=True).click()

    def run_until(target):
        page.get_by_label('运行速度').select_option('8')
        click('开始' if int(page.locator('.step strong').inner_text())==0 else '继续')
        page.wait_for_function("k=>Number(document.querySelector('.step strong').textContent)>=k",arg=target)
        click('暂停')

    def capture(name):
        if '--screens' in sys.argv:
            folder = ROOT.parent/'docs/screens'
            folder.mkdir(parents=True, exist_ok=True)
            page.screenshot(path=folder/f'{name}.png', full_page=True, animations='disabled')

    def current():
        with page.expect_download() as info:
            click('导出 JSON')
        return json.loads(info.value.path().read_text(encoding='utf-8'))

    def fault(k):
        click('故障注入')
        page.get_by_label('故障类型').select_option(str(k))
        click('注入并推进')

    click('暂停')
    first=current()
    assert first['frames'][-1]['step']>=20
    assert first['frames'][-1]['step']==int(page.locator('.step strong').inner_text())
    assert len(page.locator('.node').all())==6
    assert len(page.locator('.chart path').all())==2
    page.get_by_label('曲线指标').select_option('gap')
    assert len(page.locator('.chart path').all())==1
    page.get_by_label('曲线指标').select_option('balance')
    click('单步')
    assert current()['frames'][-1]['step']==len(first['frames'])
    run_until(65)
    capture('vpp')
    page.locator('.edge').first.click()
    click('注入并推进')
    assert not current()['frames'][-1]['edges'][0]['up']
    click('网络恢复')
    click('边缘计算')
    click('暂停')
    run_until(25)
    page.locator('.node').first.click()
    click('节点测试')
    click('注入并推进')
    expect(page.locator('.mode')).to_have_text('局部聚类')
    assert current()['frames'][-1]['shortage']>=5
    run_until(40)
    capture('edge')
    click('工业物联网')
    click('暂停')
    run_until(28)
    fault(5)
    expect(page.locator('.log')).to_contain_text('invalid report')
    fault(6)
    run_until(39)
    fault(7)
    expect(page.locator('.mode')).to_have_text('完全自治')
    run_until(46)
    capture('iiot')
    click('网络恢复')
    page.get_by_label('运行速度').select_option('8')
    click('继续')
    expect(page.locator('.mode')).to_have_text('全局协同')
    click('暂停')
    recovered=current()
    expect(page.locator('.log')).to_contain_text('恢复全局用时')
    assert recovered['frames'][-1]['switches']>=3
    assert recovered['frames'][-1]['nodes'][0]['trust']==1
    click('实验参数')
    page.get_by_label('节点数').fill('10')
    page.get_by_label('迭代上限').fill('8')
    page.get_by_role('dialog').get_by_label('随机种子').fill('91')
    page.get_by_label('事件阈值').fill('0.4')
    click('应用并运行')
    expect(page.locator('.step')).to_contain_text('已结束')
    trial=current()
    assert trial['config']['seed']==91 and trial['config']['threshold']==.4
    assert len(trial['frames'])==9 and len(trial['frames'][-1]['nodes'])==10
    click('重置')
    assert len(current()['frames'])==1
    for width in [1920,1280,1024,768,390]:
        page.set_viewport_size({'width':width,'height':900})
        assert page.evaluate("document.documentElement.scrollWidth <= window.innerWidth"),width
    # Load the single-file build again with network access disabled.
    if (ROOT/'dist/MoonResilient-ADMM.html').exists():
        page.set_viewport_size({'width':1440,'height':1000})
        page.context.set_offline(True)
        page.goto((ROOT/'dist/MoonResilient-ADMM.html').as_uri())
        click('暂停')
        for key in ['mild','severe','burst','recovery','stale','rescued','timeout','large']:
            page.get_by_label('复现实验').select_option(key)
            final = current()['frames'][-1]
            assert final['step']==600
            if key=='stale':
                assert not final['converged'] and final['blocked']==1 and final['kkt']<=.001
            if key=='rescued':
                assert final['converged'] and final['relayed']>0 and final['kkt']<=.001
            if key=='timeout':
                assert not final['converged'] and final['resyncs']==1
            if key=='large':
                assert final['converged'] and len(final['nodes'])==100 and final['kkt']<=.001
            if key=='recovery':
                assert final['converged'] and final['resyncs']==2
                expect(page.locator('.log')).to_contain_text('持续收敛')
        for index in range(3,8):
            page.get_by_label('更多场景').select_option(str(index))
            click('暂停')
            assert current()['config']['scene']==index
        page.get_by_label('回放文件').set_input_files(ROOT/'example-replay.json')
        expect(page.locator('.notice')).to_contain_text('重算至第 600 步')
        result=current()
        assert result['frames'][100]['shortage']==4
        assert result['frames'][-1]['converged']
        assert result['frames'][-1]['kkt']<=.001
        with page.expect_download() as saved:
            click('保存回放')
        click('重置')
        page.get_by_label('回放文件').set_input_files(saved.value.path())
        expect(page.locator('.notice')).to_contain_text('重算至第 600 步')
        assert current()==result
        page.get_by_label('回放文件').set_input_files({'name':'bad.json','mimeType':'application/json','buffer':b'{"config":false}'})
        expect(page.locator('.notice')).to_contain_text('导入失败')
        assert current()==result
        with page.expect_download() as doc:
            click('下载报告')
        assert '独立 KKT' in doc.value.path().read_text(encoding='utf-8-sig')
        page.set_default_timeout(20000)
        legacy=dict(scene=2,n=33,steps=561,seed=42,loss=0,burst=False,relay=True,
                    delay=0,threshold=0.02,heartbeat=5,algorithm=2)
        page.get_by_label('回放文件').set_input_files({'name':'early.json','mimeType':'application/json',
            'buffer':json.dumps({'config':legacy}).encode()})
        expect(page.locator('.state')).to_have_text('KKT 超限')
        assert not current()['frames'][-1]['verified']
        for preset in ('factoryOld','factory','ringBurst','fastBurst','meshBurst','delayed','dual','diverse','budget','triangles','reserve','cascade',
                       'economy','historicBudget','historicEconomy','historicCascade','reroute'):
            page.get_by_label('复现实验').select_option(preset)
            with page.expect_download() as info:
                click('保存回放')
            cmd=json.loads(info.value.path().read_text(encoding='utf8'))
            assert cmd['schema']==1 and cmd['version']=='0.7.0'
            assert cmd['effective']['edges']==(99 if preset.startswith('factory') else 300 if preset in ('triangles','reserve','cascade','historicCascade','reroute') else 200 if preset in ('meshBurst','delayed','dual','diverse','budget','economy','historicBudget','historicEconomy') else 100)
            if preset in ('factory','meshBurst','dual'):
                expect(page.locator('.state')).to_have_text('联合通过')
            if preset in ('factoryOld','ringBurst','delayed'):
                expect(page.locator('.state')).not_to_have_text('联合通过')
        click('规模对照')
        click('运行对照')
        click('停止计算')
        expect(page.get_by_role('button', name='运行对照')).to_be_enabled()
        click('运行对照')
        expect(page.locator('.scale tbody tr')).to_have_count(7, timeout=120000)
        with page.expect_download() as result:
            click('导出 CSV')
        lines=(ROOT.parent/'results/v050/trials.csv').read_text(encoding='utf8').splitlines()
        expected=[lines[0]]+[r for r in lines if r.startswith('1000,combo,791901009,') and r.split(',')[4]=='600']
        actual=result.value.path().read_text(encoding='utf8').splitlines()
        assert len(expected)==7 and len(actual)==8
        assert [','.join(r.split(',')[:31]) for r in actual[:7]]==expected
        study=(ROOT.parent/'results/v060/trials.csv').read_text(encoding='utf8').splitlines()
        pair=[r.split(',',1)[1] for r in study if r.startswith('archive,1000,combo,791901009,') and r.split(',')[5]=='600']
        assert [actual[5],actual[7]]==pair
        assert actual[0]==study[0].split(',',1)[1]
        for row in actual[1:]:
            vals=row.split(',')
            assert len(vals)==37 and int(vals[29])+sum(map(int,vals[31:35]))==100
        if '--screens' in sys.argv:
            page.screenshot(path=ROOT.parent/'docs/screens/scale.png',animations='disabled')
        page.set_viewport_size({'width':390,'height':844})
        assert page.locator('.scale').evaluate('(d)=>d.scrollWidth<=d.clientWidth')
        click('关闭规模对照')
        print('Offline 1,000-node runs match the seven command-line trials')
        print('Offline build, all presets, replay, invalid import rollback and text report passed')
    browser.close()
    assert not errors,errors
    print("Chromium passed controls, topology, seeded JSON export, three scenes, fault recovery and responsive layout.")
server.shutdown()
