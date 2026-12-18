// Port of src/GrandStrategy.Sim/Simulation/SimulationConfig.cs.
// Every tuning number in one place; docs/balance.md explains each one.
class SimulationConfig {
  int populationPerSquareDegree = 900;
  int minProvincePopulation = 5;
  int maxProvincePopulation = 400000;
  int startingTreasury = 120;
  int startingManpower = 60;
  int startingArmyStrength = 6;
  int startingArmyPerProvinces = 12;
  int recruitCostPerThousand = 4;
  int maxRecruitPerOrder = 200;

  int ticksPerDay = 24;
  int supplyRecalcTicks = 6;
  int economyTicks = 720;
  int aiDecisionTicks = 24;
  int situationCheckTicks = 48;
  int resistanceIntervalTicks = 6;
  double foodSelfSufficiency = 0.8;
  double waterSelfSufficiency = 0.85;
  int peoplePerWeaponsUnit = 2000;
  double goodsPerWealth = 0.12;
  double weaponsPerThousandPeople = 0.05;
  int peoplePerFoodUnit = 900;
  int peoplePerWaterUnit = 1200;
  int peoplePerGoodsUnit = 600;
  int shortageUnrest = 4;
  double goodsValuePerUnit = 1.2;
  int buildMonthsToComplete = 100;
  int autoBuildReserve = 60;

  double taxIncomePerWealth = 0.6;
  double armyUpkeepPerThousand = 0.35;
  int maxTreasury = 100000;

  int maxSupplyHops = 40;
  int seaLinkDegrees = 8;
  int maxSeaLinks = 10;
  int supplyLossPerHop = 1;
  int cutSupplyPenalty = 35;

  int baseMoveTicksPerProvince = 20;
  int fuelPerProvince = 25;
  int fuelRefillPerTick = 1;
  double combatAttackerBonus = 1.0;
  double combatDefenderBonus = 1.25;
  double fortificationBonus = 0.06;
  int combatAttritionPercent = 3;
  int occupationStrengthRatioPercent = 150;

  int borderProvinceSample = 6;
  double aggressionWarThreshold = 18;
  double peaceThreshold = -10;

  int reputationMemoryYears = 100;

  int catchUpChunkTicks = 240;
  int catchUpMaxReportEvents = 40;
}
