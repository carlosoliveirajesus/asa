from datetime import datetime
from typing import Optional  # <--- Faltava esse!
from pydantic import BaseModel, Field

class ParkingBase(BaseModel):
    placa: str

class ParkingCreate(ParkingBase):
    pass

class ParkingResponse(ParkingBase):
    id: int
    #carro: CarResponse
    entrada: datetime
    saida: Optional[datetime]
    valor_pago: Optional[float]
    status: str

    class Config:
        orm_mode = True


