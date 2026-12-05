import { useTranslation } from 'react-i18next';

import { getNutrientMetadata } from '@/utils/nutrientUtils';

import type { DayTotals } from './NutritionSummaryCard';

export type MacroTotals = Pick<DayTotals, 'carbs' | 'protein' | 'fat'>;

const caloriesPerGram = { carbs: 4, protein: 4, fat: 9 };
const DailyMacroPie = ({ totals }: { totals: MacroTotals }) => {
  const { i18n, t } = useTranslation();
  const macro = (key: keyof MacroTotals) => ({
    key,
    grams: totals[key],
    calories: totals[key] * caloriesPerGram[key],
    nutrient: getNutrientMetadata(key),
  });
  const carbs = macro('carbs');
  const protein = macro('protein');
  const fat = macro('fat');
  const macros = [carbs, protein, fat];
  const totalCalories = macros.reduce((sum, macro) => sum + macro.calories, 0);
  const grams = new Intl.NumberFormat(i18n.resolvedLanguage, {
    maximumFractionDigits: 1,
  });
  const percent = new Intl.NumberFormat(i18n.resolvedLanguage, {
    style: 'percent',
    maximumFractionDigits: 1,
  });

  const share = (calories: number) =>
    totalCalories > 0 ? calories / totalCalories : 0;
  const carbEnd = share(carbs.calories) * 100;
  const proteinEnd = share(carbs.calories + protein.calories) * 100;
  const colors = [
    `${carbs.nutrient.chartColor} 0% ${carbEnd}%`,
    `${protein.nutrient.chartColor} ${carbEnd}% ${proteinEnd}%`,
    `${fat.nutrient.chartColor} ${proteinEnd}% 100%`,
  ];

  return (
    <section className="space-y-3 border-t border-border/40 pt-4">
      <h3 className="text-sm font-semibold">
        {t('diary.dailyMacroPie.title', 'Daily Macro Split')}
      </h3>
      {totalCalories > 0 ? (
        <div className="flex flex-wrap items-center justify-center gap-4">
          <div
            aria-hidden="true"
            className="size-24 shrink-0 rounded-full ring-1 ring-border"
            style={{ background: `conic-gradient(${colors.join(', ')})` }}
          />
          <dl className="min-w-36 flex-1 space-y-2 text-xs">
            {macros.map(({ key, nutrient, grams: amount, calories }) => (
              <div
                className="flex items-center justify-between gap-3"
                key={key}
              >
                <dt className="flex items-center gap-2">
                  <span
                    aria-hidden="true"
                    className="size-2.5 shrink-0 rounded-full"
                    style={{ backgroundColor: nutrient.chartColor }}
                  />
                  {t(nutrient.label, nutrient.defaultLabel)}
                </dt>
                <dd className="flex shrink-0 gap-2 tabular-nums">
                  {t('diary.dailyMacroPie.grams', '{{amount}} g', {
                    amount: grams.format(amount),
                  })}
                  <span className="min-w-10 text-right text-muted-foreground">
                    {percent.format(share(calories))}
                  </span>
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
