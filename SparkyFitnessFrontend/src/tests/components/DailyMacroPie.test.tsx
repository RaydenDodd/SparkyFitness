import '@testing-library/jest-dom';
import { fireEvent, render, screen, within } from '@testing-library/react';

import DailyMacroPie from '@/pages/Diary/DailyMacroPie';

describe('DailyMacroPie', () => {
  it('shows gram totals and each macro’s share of calories', () => {
    render(<DailyMacroPie totals={{ carbs: 60, protein: 20, fat: 20 }} />);

    const carbs = screen.getByText('Carbs').closest('dt')!.parentElement!;
    const protein = screen.getByText('Protein').closest('dt')!.parentElement!;
    const fat = screen.getByText('Fat').closest('dt')!.parentElement!;

    expect(within(carbs).getByText('60 g')).toBeInTheDocument();
    expect(within(carbs).getByText('48%')).toBeInTheDocument();
    expect(within(protein).getByText('20 g')).toBeInTheDocument();
    expect(within(protein).getByText('16%')).toBeInTheDocument();
    expect(within(fat).getByText('20 g')).toBeInTheDocument();
    expect(within(fat).getByText('36%')).toBeInTheDocument();
  });

  it('shows the hovered slice’s label, grams and calorie share', async () => {
    const { container } = render(
      <DailyMacroPie totals={{ carbs: 60, protein: 20, fat: 20 }} />
    );
    const carbsSlice = container.querySelector('.recharts-pie-sector');
    expect(carbsSlice).toBeInTheDocument();

    fireEvent.mouseEnter(carbsSlice!);
    const tooltip = within(await screen.findByRole('tooltip'));
    expect(tooltip.getByText('Carbs')).toBeInTheDocument();
    expect(tooltip.getByText('60 g')).toBeInTheDocument();
    expect(tooltip.getByText('48%')).toBeInTheDocument();
  });

  it('shows an empty state on days without macro totals', () => {
    render(<DailyMacroPie totals={{ carbs: 0, protein: 0, fat: 0 }} />);

    expect(
      screen.getByText('No macros logged for this day.')
    ).toBeInTheDocument();
    expect(screen.queryByText('Carbs')).not.toBeInTheDocument();
  });
});
