import '@testing-library/jest-dom';
import { render, screen, within } from '@testing-library/react';

import DailyMacroPie from '@/pages/Diary/DailyMacroPie';

describe('DailyMacroPie', () => {
  it('shows gram totals and each macro’s share of calories', () => {
    render(<DailyMacroPie totals={{ carbs: 60, protein: 20, fat: 20 }} />);

    const carbs = screen.getByText('Carbohydrates').parentElement!;
    const protein = screen.getByText('Protein').parentElement!;
    const fat = screen.getByText('Fat').parentElement!;

    expect(within(carbs).getByText('60 g')).toBeInTheDocument();
    expect(within(carbs).getByText('48%')).toBeInTheDocument();
    expect(within(protein).getByText('20 g')).toBeInTheDocument();
    expect(within(protein).getByText('16%')).toBeInTheDocument();
    expect(within(fat).getByText('20 g')).toBeInTheDocument();
    expect(within(fat).getByText('36%')).toBeInTheDocument();
  });

  it('shows an empty state on days without macro totals', () => {
    render(<DailyMacroPie totals={{ carbs: 0, protein: 0, fat: 0 }} />);

    expect(
      screen.getByText('No macros logged for this day.')
    ).toBeInTheDocument();
    expect(screen.queryByText('Carbohydrates')).not.toBeInTheDocument();
  });
});
