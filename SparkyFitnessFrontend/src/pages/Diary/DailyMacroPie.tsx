import { useTranslation } from 'react-i18next';
import { Pie, PieChart, Tooltip } from 'recharts';

import { getNutrientMetadata } from '@/utils/nutrientUtils';

import type { DayTotals } from './NutritionSummaryCard';

export type MacroTotals = Pick<DayTotals, 'carbs' | 'protein' | 'fat'>;

const caloriesPerGram = { carbs: 4, protein: 4, fat: 9 };

const DailyMacroPie = ({ totals }: { totals: MacroTotals }) => {
  const { i18n, t } = useTranslation();
  const keys = ['carbs', 'protein', 'fat'] as const;
  const totalCalories = keys.reduce(
    (sum, key) => sum + totals[key] * caloriesPerGram[key],
    0
  );
  const grams = new Intl.NumberFormat(i18n.resolvedLanguage, {
    maximumFractionDigits: 1,
  });
  const percent = new Intl.NumberFormat(i18n.resolvedLanguage, {
    style: 'percent',
    maximumFractionDigits: 1,
  });

  const macros = keys.map((key) => {
    const nutrient = getNutrientMetadata(key);
    const calories = totals[key] * caloriesPerGram[key];
    return {
      key,
      label:
        key === 'carbs'
          ? t('diary.dailyMacroPie.carbs', 'Carbs')
          : t(nutrient.label, nutrient.defaultLabel),
      fill: nutrient.chartColor,
      calories,
      amount: t('diary.dailyMacroPie.grams', '{{amount}} g', {
        amount: grams.format(totals[key]),
      }),
      percent: percent.format(totalCalories > 0 ? calories / totalCalories : 0),
    };
  });

  return (
    <section className="space-y-3 border-t border-border/40 pt-4">
      <h3 className="text-sm font-semibold">
        {t('diary.dailyMacroPie.title', 'Daily Macro Split')}
      </h3>
      {totalCalories > 0 ? (
        <div className="flex flex-wrap items-center justify-center gap-4">
          <div className="size-24 shrink-0">
            <PieChart
              width={96}
              height={96}
              margin={{ top: 0, right: 0, bottom: 0, left: 0 }}
            >
              <Pie
                data={macros.filter(({ calories }) => calories > 0)}
                dataKey="calories"
                nameKey="label"
                startAngle={90}
                endAngle={-270}
                outerRadius={47}
                stroke="var(--border)"
                isAnimationActive={false}
              />
              <Tooltip
                allowEscapeViewBox={{ x: true, y: true }}
                isAnimationActive={false}
                wrapperStyle={{ zIndex: 10 }}
                content={({ active, payload }) => {
                  const macro = macros.find(
                    ({ label }) => label === payload[0]?.name
                  );
                  if (!active || !macro) return null;

                  return (
                    <div
                      role="tooltip"
                      className="whitespace-nowrap rounded-md border bg-popover px-2.5 py-1.5 text-xs text-popover-foreground shadow-sm"
                    >
                      <div className="font-semibold">{macro.label}</div>
                      <div className="mt-0.5 flex gap-2 tabular-nums">
                        <span>{macro.amount}</span>
                        <span className="text-muted-foreground">
                          {macro.percent}
                        </span>
                      </div>
                    </div>
                  );
                }}
              />
            </PieChart>
          </div>
          <dl className="grid min-w-36 flex-1 grid-cols-[minmax(0,1fr)_max-content_max-content] items-center gap-x-2 gap-y-2 text-xs">
            {macros.map(({ key, label, fill, amount, percent }) => (
              <div
                className="col-span-3 grid grid-cols-subgrid items-center"
                key={key}
              >
                <dt className="flex min-w-0 items-center gap-2">
                  <span
                    aria-hidden="true"
                    className="size-2.5 shrink-0 rounded-full"
                    style={{ backgroundColor: fill }}
                  />
                  <span className="[overflow-wrap:anywhere]">{label}</span>
                </dt>
                <dd className="col-span-2 grid grid-cols-subgrid whitespace-nowrap text-right tabular-nums">
                  <span>{amount}</span>
                  <span className="text-muted-foreground">{percent}</span>
                </dd>
              </div>
            ))}
          </dl>
        </div>
      ) : (
        <p className="text-xs text-muted-foreground">
          {t('diary.dailyMacroPie.empty', 'No macros logged for this day.')}
        </p>
      )}
    </section>
  );
};

export default DailyMacroPie;
