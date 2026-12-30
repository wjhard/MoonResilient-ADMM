# Optimization and fault handling

## Allocation problem

Each [node](../model.mbt) supplies a scalar continuous resource $x_i$ within finite lower and upper bounds $\ell_i,h_i$. The signed local share $d_i$ contributes to a single equality.

$$
\min_x\ \sum_i (a_i x_i^2+b_i x_i),\qquad
\sum_i x_i=\sum_i d_i=D,\qquad \ell_i\le x_i\le h_i .
$$

Strictly positive $a_i$ makes the objective strictly convex. If $\sum_i\ell_i\le D\le\sum_i h_i$, the feasible set is nonempty and compact, so the allocation exists and is unique. The price can be nonunique when every coordinate is at a bound. An infeasible model raises **Infeasible** with a positive shortage or negative unavoidable excess. A feasible model can become locally infeasible after a split.

The implementation uses finite double precision. It requires $a_i\ge10^{-10}$ and bounds the absolute value of each input field by $10^{10}$. The penalty must lie in $[10^{-10},10^{10}]$. These checks catch some numerical failures, but a large price offset relative to curvature can still destroy precision. Scale inputs before interpreting absolute tolerances. The model contains no discrete choices, flow constraints, ramp limits or intertemporal dynamics.

## From allocation to edge consensus

Let $f_i$ be the local quadratic extended by $+\infty$ outside its box. Use the Lagrangian $\sum_i f_i(x_i)-p(\sum_i x_i-D)$. Maximizing over each feasible $x_i$ in the conjugate gives

$$
f_i^*(p)=\max_{\ell_i\le x\le h_i}(p x-f_i(x)),\qquad
x_i(p)=(f_i^*)'(p)=\operatorname{clip}\left(\frac{p-b_i}{2a_i},\ell_i,h_i\right).
$$

Minimizing $\sum_i[f_i^*(p)-d_i p]$ finds a clearing price. On a connected graph, duplicate the price at each node and impose $p_i=z_e=p_j$ on every edge $e=(i,j)$. This forces a common price. Removing edges relaxes that condition across components and leaves each component with the sum of its local demand shares.

The [solver](../consensus.mbt) applies scaled ADMM to this price consensus problem. For an active degree $m_i>0$, let $w_i=\rho m_i$, and $v_i=d_i+\rho\sum_{e\ni i}(z_e-u_{ie})$. With all edges held fixed the local derivative is $x_i(p)+w_i p-v_i$. It is strictly increasing. Its zero in the free branch is

$$
p_i^{\mathrm{free}}=\frac{v_i+b_i/(2a_i)}{w_i+1/(2a_i)}.
$$

If the unconstrained supply at that price falls outside the box, solve on the corresponding constant branch using $p_i=(v_i-\ell_i)/w_i$ or $p_i=(v_i-h_i)/w_i$. A node of degree zero sets $x_i=\operatorname{clip}(d_i,\ell_i,h_i)$ directly. No division by zero or borrowing across a disconnected graph occurs.

Each pair starts with zero multipliers. The two scaled multipliers remain opposites, so only the left multiplier is stored. For accepted prices $\hat p_i,\hat p_j$ the update is

$$
z_e^+=\tfrac12(\hat p_i+\hat p_j),\qquad
u_{ie}^+=u_{ie}+\tfrac12(\hat p_i-\hat p_j),\qquad
u_{je}^+=-u_{ie}^+ .
$$

On a clean graph with Standard, both samples come from the current tick. This gives the ordinary synchronous consensus iteration. See [Boyd et al. on scaled ADMM and residuals](https://web.stanford.edu/~boyd/papers/admm_distr_stats.html) and the [MATLAB trace check](CROSSCHECK.md). Under delay, loss, event gating or reconfiguration, samples may come from different ticks and an edge may skip an update. The experiments test these variants empirically. No convergence guarantee under arbitrary faults is assumed.

## Channel and trigger

Each direction has a separate seeded [Gilbert-Elliott process](../channel.mbt). At every tick it draws a transition, a loss and a uniform integer lag from zero to the configured delay inclusive. The transition uses the Good-to-Bad or Bad-to-Good probability of the initial state for that tick. Loss uses the resulting state. Silence and disabled links still consume all three draws. This pairs potential impairments across algorithms for the same seed, edge order and channel schedule.

Quality is the fraction of successful **potential** transmissions over 24 ticks, initialized with successes. This simulated side information is available even during silence. It ignores latency, which is tracked separately. The displayed link quality averages the two directions and is zero if unreachable. Network quality $Q$ averages all configured links, with zero for an empty graph.

- Standard attempts both directions on every active edge each tick.
- Event sends on the first opportunity, after a reset, at the heartbeat interval, or when the absolute change from the last attempted price exceeds $\theta/(1+A/20)$, where $A$ is the tick count since the last resynchronization of this edge.
- Adaptive shortens the heartbeat to at most two ticks when the link quality is below 0.8 or during the first 32 ticks after an edge reset. It uses the same trigger and also retries immediately when the age of the most recently accepted send timestamp exceeds heartbeat plus configured maximum lag. The simulator knows the cache age. No acknowledgment traffic is modeled. All retries count as sends.

[Mailboxes](../transport.mbt) reject unknown senders, mutations relative to an immutable original, non-finite values, nonincreasing sequence numbers, future timestamps and messages older than TTL. An expired cache cannot complete a pending pair. Missing data leave the last committed edge state in place. Queue flushes and rejected arrivals contribute to the stale count. With relay enabled, per-hop attempts and end-to-end acceptance are separate counters.

The saving field is $1-S/O$ for $S$ attempted sends and $O$ active directional opportunities, or zero when $O=0$. It measures suppression on the active graph. A change in active links changes the denominator, so report absolute counts and unmet demand alongside this ratio.

### Adaptive recovery on burst channels

[Relay](../relay.mbt) can copy a real transmission when the last accepted timestamp is older than the configured heartbeat plus maximum lag. Copies start at least two ticks apart on each directed edge. A breadth-first search omits the direct edge and returns a shortest active path. Its input excludes the current drop draws. Each flight tries one hop per tick, starting on the next tick. A loss delays the same hop until the next tick. A successful hop incurs the wire lag. A copy cannot outlive min(TTL, 12) ticks, supersede a newer accepted sequence or cross an active membership change. All copies retain the original timestamp and sequence number.

Hop attempts and losses contribute to the totals. Retries share the simulated channel draw with other traffic in the same direction and tick. Route discovery, acknowledgements, feedback, and contention have no separate traffic model. A burst link returning from a timeout causes 48 ticks of full-rate updates on active edges. The stop test and TTL do not change. [Experiments](RESULTS_030.md) cover both improvements and remaining failures.

## Ordered mode decisions

![Adaptive transitions](../results/figures/arch-modes.svg)

[The supervisor](../control.mbt) starts according to connectivity, with its first dwell test already satisfied. A live link must be enabled and both endpoints admitted. Adaptive times out an active edge after 16 consecutive ticks of bidirectional probe loss or a one-way sample age greater than max(48, TTL + configured heartbeat). The latter allows two channel-history windows. The separate stop freshness check remains TTL plus configured heartbeat. A timed-out link is eligible to rejoin after at least one probe succeeds in the current tick, both directional qualities reach $H$ and its configured delay is at most TTL. Disabling it clears that timeout flag. Defaults are $L=0.30$, $H=0.40$ and dwell of 6 ticks. Dwell is measured from a mode change.

Apply the first matching rule at each sensing step.

1. No live links forces Autonomous. In Adaptive, all link qualities below $L/2$ also force Autonomous if the graph is disconnected, dwell has elapsed, or the current mode is outside Global.
2. Standard and Event otherwise use Global on a connected live graph and Local on a split. They apply no quality filter.
3. Adaptive holds Autonomous until dwell has elapsed and $Q\ge L$.
4. A connected graph with elapsed dwell and $Q<L/2$ goes directly to Autonomous.
5. A disconnected graph selects Local. A split can interrupt Global before dwell expires.
6. From Global, enter Local if dwell has elapsed and $Q<L$. Otherwise stay in Global.
7. From Local or a recovering Autonomous state, enter Global if dwell has elapsed and $Q\ge H$. Otherwise select Local.

Adaptive Local uses only live links with quality at least $L/2$. It can have one component while waiting for recovery. Each active component runs the same local update, with singleton fallback. Reachability, mode or active-link changes clear the convergence streak. Edges changing active status start a new epoch, flush queues and reset consensus variables. If such an edge touches a previously infeasible component, its internal active edges also reset to prevent unbounded prices contaminating a merge. Other edges retain state.

An invalid simulated resource report reduces trust by 0.65, clipped at zero. An admitted score of at least 0.5 can recover by 0.02 per valid report up to 1. A report must be finite, in bounds and within tolerance of the simulated allocation. The supervisor excludes low-trust nodes from communication on the next sensing pass. Operator restoration resets trust, connectivity settings and channels to the initial configuration. It does not rewind the random streams, counters or history. These checks rely on trusted in-process state and provide no cryptographic proof.

## Diagnostics and independent validation

For active edges, the [engine](../engine.mbt) uses current **local** prices for the primal residual, including when a pair has held its old state. For the dual residual it sums price changes on incident edges before taking the norm.

$$
r=\sqrt{\sum_{e=(i,j)}[(p_i-z_e)^2+(p_j-z_e)^2]},\qquad
s=\rho\sqrt{\sum_i\left[\sum_{e\ni i}(z_e^+-z_e^{old})\right]^2}.
$$

Here $z_e$ in $r$ denotes the post-update value. The engine requires $r$, $s$ and $|\sum_i x_i-D|$ each at or below tolerance for three consecutive ticks in Global, with a single-node exception to the mode requirement. All active directions must have accepted a sample sent strictly after their own last epoch boundary and no older than TTL plus heartbeat. The initial boundary is tick zero. A fixed budget can continue past this test and later lose convergence. Early exit is opt-in. The stop test does not certify optimality.

For component $C$, define $B_C=\sum_{i\in C}(x_i-d_i)$. Unmet demand sums $\max(0,-B_C)$ and surplus sums $\max(0,B_C)$. Global balance $|\sum_C B_C|$ can mask simultaneous shortfalls and surpluses. Structural shortage uses $\max(0,\sum_{i\in C}(d_i-h_i))$ per component and structural excess uses $\max(0,\sum_{i\in C}(\ell_i-d_i))$. A locally infeasible nontrivial component can accumulate large prices. Its residuals and shortages remain visible.

The [independent verifier](../verification/reference.mbt) brackets prices by the extreme endpoint derivatives and checks endpoints and midpoints over at most 160 trials. It retains the closest balance and rejects a mismatch above $10^{-10}(1+|D|)$. For a candidate price $p$ let $g_i=2a_i x_i+b_i-p$. Interior points require $g_i=0$, lower bounds require $g_i\ge0$ and upper bounds require $g_i\le0$. Fixed coordinates impose no price restriction. The verifier returns the largest violation across these tests, balance and the box. In the benchmark the candidate price is the independent reference price. An infeasible allocation can have a smaller objective than the feasible optimum, so an absolute cost difference alone cannot rank methods.
