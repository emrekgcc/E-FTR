from datetime import date
from typing import Literal

from pydantic import Field, model_validator
from .schemas import Input

MEALS = ('breakfast', 'morning_snack', 'lunch', 'afternoon_snack', 'dinner', 'evening_snack')


class NutrientsInput(Input):
    kcal: float | None = Field(default=None, ge=0, le=100000)
    protein_g: float = Field(ge=0, le=100000)
    carbohydrate_g: float = Field(ge=0, le=100000)
    fat_g: float = Field(ge=0, le=100000)
    fiber_g: float | None = Field(default=None, ge=0, le=100000)


class FoodInput(Input):
    name: str = Field(min_length=2, max_length=160)
    category: str = Field(default='Özel ürün ve tarifler', min_length=2, max_length=80)
    basis_grams: float = Field(default=100, gt=0, le=100000)
    nutrients: NutrientsInput
    recipe: str = Field(default='', max_length=8000)

    @model_validator(mode='after')
    def mass_balance(self):
        nutrients = self.nutrients
        if nutrients.protein_g + nutrients.carbohydrate_g + nutrients.fat_g > self.basis_grams * 1.01:
            raise ValueError('Makroların toplamı belirtilen ürün/tarif ağırlığını aşamaz.')
        if nutrients.fiber_g is not None and nutrients.fiber_g > self.basis_grams:
            raise ValueError('Lif miktarı ürün/tarif ağırlığını aşamaz.')
        if nutrients.kcal is not None and nutrients.kcal > self.basis_grams * 10:
            raise ValueError('Enerji değeri ile ürün/tarif ağırlığını kontrol edin.')
        return self


class EnergyInput(Input):
    method: Literal['manual', 'mifflin_st_jeor']
    maintenance_kcal: float | None = Field(default=None, gt=0, le=10000)
    weight_kg: float | None = Field(default=None, ge=30, le=300)
    height_cm: float | None = Field(default=None, ge=100, le=250)
    age: int | None = Field(default=None, ge=19, le=78)
    sex_coefficient: Literal['male', 'female'] | None = None
    activity_factor: float | None = Field(default=None, ge=1, le=2.5)
    eligibility_confirmed: bool = False
    note: str = Field(default='', max_length=1000)

    @model_validator(mode='after')
    def complete_estimate(self):
        if self.method == 'manual' and self.maintenance_kcal is None:
            raise ValueError('Kilo koruma enerji değerini girin.')
        if self.method == 'mifflin_st_jeor':
            if not self.eligibility_confirmed or any(getattr(self, field) is None for field in ('weight_kg', 'height_cm', 'age', 'sex_coefficient', 'activity_factor')):
                raise ValueError('Denklem için tüm bilgileri ve uygunluk onayını tamamlayın.')
        return self


class MealEntryInput(Input):
    food_id: str = Field(min_length=1, max_length=80)
    grams: float = Field(gt=0, le=5000)
    meal: Literal['breakfast', 'morning_snack', 'lunch', 'afternoon_snack', 'dinner', 'evening_snack']
    note: str = Field(default='', max_length=1000)


class NutritionDayInput(Input):
    day: int = Field(ge=0, le=6)
    complete: bool = False
    entries: list[MealEntryInput] = Field(default_factory=list, max_length=60)

    @model_validator(mode='after')
    def nonempty_complete_day(self):
        if self.complete and not self.entries:
            raise ValueError('Boş bir gün tamamlandı olarak işaretlenemez.')
        return self


class TemplateInput(Input):
    title: str = Field(min_length=2, max_length=150)
    days: list[NutritionDayInput] = Field(min_length=1, max_length=7)

    @model_validator(mode='after')
    def unique_days(self):
        if len({day.day for day in self.days}) != len(self.days):
            raise ValueError('Aynı gün birden fazla kez gönderilemez.')
        if not any(day.entries for day in self.days):
            raise ValueError('En az bir öğüne besin ekleyin.')
        return self


class NutritionPlanInput(TemplateInput):
    week_start: date
    energy: EnergyInput | None = None
    expected_revision: int = Field(default=0, ge=0)

    @model_validator(mode='after')
    def monday_start(self):
        if self.week_start.weekday() != 0:
            raise ValueError('Haftalık plan pazartesi tarihiyle başlamalıdır.')
        return self
