function crosscheck(source)
% Run original MATLAB functions in a clean reference checkout.
% From MoonResilient: matlab -batch "addpath('scripts'); crosscheck"
root = fileparts(fileparts(mfilename('fullpath')));
if nargin == 0
    source = fullfile(fileparts(root), 'reference');
end
previous = pwd;
restore = onCleanup(@() cd(previous));
cd(source)
[status, revision] = system('git rev-parse HEAD');
assert(status == 0 && strcmp(strtrim(revision), 'e1699b9fc95ecc8fa5ca8dbef0837c4613c26b5c'), ...
    'Expected the source revision pinned in docs/MIGRATION.md.');
[status, dirty] = system('git status --porcelain');
assert(status == 0 && isempty(dirty), 'Use a clean checkout.');
originalPath = path;
cleanupPath = onCleanup(@() path(originalPath));
addpath(fullfile(pwd,'matlab','core'), fullfile(pwd,'matlab','config'))
out = fullfile(root, 'results', 'matlab');
if ~isfolder(out)
    mkdir(out)
end
cfg = vpp_config();
D = 150;
cost = @(x) sum(cfg.cost_a(1:5).*x.^2+cfg.cost_b(1:5).*x);
report = struct('source', strtrim(revision), 'matlab', version, ...
    'utc', char(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd HH:mm:ss')), ...
    'demand_MW', D, 'cfg', cfg);
for j=1:5
    scenario = cfg.(sprintf('scenario%d',max(1,j-1)));
    method = "robust";
    if j==1
        method = "standard";
    end
    first = inf;
    last = inf;
    if isfield(scenario,'break_start')
        first = scenario.break_start;
        last = scenario.break_end;
    end
    seed = cfg.random_seed + j;
    rng(seed, 'twister')
    [x,~,~,~,sends,k,~,history,diagnostics] = distributed_edge_admm( ...
        D,cfg,scenario.delay,scenario.loss,first,last,method,cfg.max_iter);
    assert(~diagnostics.uses_centralized_reference)
    report.runs(j) = struct('method',method,'scenario',scenario,'seed',seed, ...
        'diagnostics',diagnostics,'k',k,'node_broadcasts',sends,'x',x,'cost',cost(x));
    if j == 1
        writetable(array2table([(1:k)',history'], 'VariableNames', ...
            {'step','PV1','PV2','Wind3','Wind4','BESS5'}), fullfile(out,'standard.csv'))
    end
end
[xstar,~,target] = economic_dispatch_solution(D,cfg);
assert(target == D && abs(sum(xstar)-D) < 1e-9)
report.reference = struct('x',xstar,'cost',cost(xstar));
for j = 1:numel(report.runs)
    run = report.runs(j);
    err = norm(run.x - xstar,inf);
    report.runs(j).max_error_MW = err;
    fprintf('%s / %s  k=%d  converged=%d  max error=%.10g MW\n', ...
        run.method,run.scenario.name,run.k,run.diagnostics.converged,err);
end
writelines(string(jsonencode(report,PrettyPrint=true)), fullfile(out,'crosscheck.json'))
assert(report.runs(1).diagnostics.converged && report.runs(1).max_error_MW < 1e-4)
end
