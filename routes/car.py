from fastapi import APIRouter, Response, status, Depends, HTTPException
from schemas.car import CarCreate, CarResponse, ParkingResponse
from models.car import Car as CarModel
from models.parking import Parking
from models.database import *
from sqlalchemy.orm import Session
from mensageria.publisher import publish_veiculo_entrou, publish_veiculo_saiu

router = APIRouter()

@router.get("/car", response_model=list[CarResponse])
def get(db: Session = Depends(get_db)):
    cars = db.query(CarModel).all()
    return cars

@router.post("/car", response_model=CarResponse, status_code=status.HTTP_201_CREATED)
def criar_carro(car: CarCreate, db: Session = Depends(get_db)):
    carro_existente = db.query(CarModel).filter(CarModel.placa == car.placa).first()

    if carro_existente:
        carro_existente.modelo = car.modelo
        carro_existente.cor = car.cor
        carro_existente.status = "ATIVO"

        db.commit()
        db.refresh(carro_existente)

        carro = carro_existente
    else:
        carro = CarModel(**car.model_dump())
        carro.status = "ATIVO"

        db.add(carro)
        db.commit()
        db.refresh(carro)

    parking_ativo = db.query(Parking).filter(
        Parking.placa == carro.placa,
        Parking.status == "ATIVO"
    ).first()

    if parking_ativo:
        raise HTTPException(
            status_code=400,
            detail="Carro já está no estacionamento"
        )

    novo_parking = Parking(
        placa=carro.placa,
        entrada=datetime.utcnow(),
        status="ATIVO"
    )

    db.add(novo_parking)
    db.commit()

    return carro
    
@router.put("/car/{placa}/saida", response_model=ParkingResponse)
def registrar_saida(placa: str, db: Session = Depends(get_db)):
    placa_upper = placa.upper()

    car = db.query(CarModel).filter(CarModel.placa == placa_upper).first()
    if not car:
        raise HTTPException(status_code=404, detail="Carro não encontrado")

    parking = db.query(Parking).filter(
        Parking.placa == placa_upper,
        Parking.status == "ATIVO"
    ).first()

    if not parking:
        raise HTTPException(status_code=404, detail="Sem entrada ativa")

    parking.registrar_saida()
    car.status = "INATIVO"

    db.commit()
    db.refresh(parking)

    return parking

@router.put("/car/{car_id}", response_model=CarResponse)
def atualizar_carro(car_id: int, dados: CarCreate, db: Session = Depends(get_db)):
    car = db.query(CarModel).filter(CarModel.id == car_id).first()

    if not car:
        raise HTTPException(status_code=404, detail="Carro não encontrado")

    #Se mudar a placa, atualiza também no parking
    if car.placa != dados.placa:
        parkings = db.query(Parking).filter(Parking.placa == car.placa).all()

        for p in parkings:
            p.placa = dados.placa

    car.placa = dados.placa
    car.cor = dados.cor
    car.modelo = dados.modelo

    db.commit()
    db.refresh(car)

    return car

@router.delete("/car/{car_id}", status_code=204)
def deletar_carro(car_id: int, db: Session = Depends(get_db)):
    car = db.query(CarModel).filter(CarModel.id == car_id).first()

    if not car:
        raise HTTPException(status_code=404, detail="Carro não encontrado")

    db.delete(car)
    db.commit()

    return