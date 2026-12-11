using System;
using GrandStrategy.Server;
using GrandStrategy.Sim.Commands;
using GrandStrategy.Sim.Hosting;

string mapPath = Environment.GetEnvironmentVariable("GS_MAP") ?? "../../data/provinces/world-1936.gsmap";
string saveDir = Environment.GetEnvironmentVariable("GS_SAVES") ?? "./saves";

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddSingleton(new WorldStore(mapPath, saveDir));
var app = builder.Build();

app.MapGet("/health", () => Results.Ok(new { ok = true, map = mapPath }));

app.MapPost("/worlds/{id}/claim", (string id, ClaimRequest request, WorldStore store) =>
{
    WorldSession session = store.Get(id, 1936UL);
    bool ok = session.Claim(request.Nation, request.Player ?? "player", out string reason);
    return ok ? Results.Ok(new { claimed = true, nation = request.Nation }) : Results.Conflict(new { claimed = false, reason });
});

app.MapPost("/worlds/{id}/orders", (string id, OrderRequest request, WorldStore store) =>
{
    WorldSession session = store.Get(id, 1936UL);
    if (!Enum.TryParse(request.Type, true, out CommandType type)) return Results.BadRequest(new { error = "unknown command type" });
    SimCommand command = new SimCommand(type, request.Nation, session.Simulation.World.Tick, request.TargetNation,
        request.ProvinceId, request.ArmyId, request.Amount, request.TextId);
    OrderTicket ticket = session.Submit(request.Nation, command, request.Player ?? "player");
    return Results.Ok(new { queued = true, submittedTick = ticket.SubmittedTick });
});

app.MapPost("/worlds/{id}/advance", (string id, AdvanceRequest request, WorldStore store) =>
{
    WorldSession session = store.Get(id, 1936UL);
    int ticks = Math.Max(1, Math.Min(720, request.Ticks));
    int applied = session.Advance(ticks);
    return Results.Ok(new { tick = session.Simulation.World.Tick, ordersApplied = applied });
});

app.MapGet("/worlds/{id}/state", (string id, long? sinceTick, string player, WorldStore store) =>
{
    WorldSession session = store.Get(id, 1936UL);
    return Results.Ok(session.State(player ?? "player", sinceTick ?? 0));
});

app.Run();
