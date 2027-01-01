INSERT OR IGNORE INTO profiles VALUES
('ines','Inés Vega','Quarry Bay','Field inspector'),
('marco','Marco Cruz','Quarry Bay','Shift lead'),
('jules','Jules Park','Pine Annex','Field inspector');

INSERT OR IGNORE INTO inspections(id,team,priority,title,asset,location,instruction,unit,target_low,target_high,modified) VALUES
('qb-01','Quarry Bay',1,'Water pump','P-014','Utility room','Check the dial and record its reading. Attach a test photo of the gauge.','psi',35,65,1794996600000),
('qb-02','Quarry Bay',2,'Packing conveyor','C-207','Line 2','Record the speed shown by the controller and report unusual vibration.','rpm',240,310,1794996600000),
('qb-03','Quarry Bay',3,'Humidity monitor','H-042','Storage bay','Read the display and inspect the enclosure for condensation.','% RH',40,68,1794996600000),
('qb-04','Quarry Bay',4,'Air compressor','A-012','Loading dock','Read the pressure at the sample port and check the test seal.','psi',85,110,1794996600000),
('pa-01','Pine Annex',1,'Workshop fan','F-310','Workshop','Check the rotation display on the test controller.','rpm',310,540,1794996600000),
('pa-02','Pine Annex',2,'Recirculation pump','P-206','West wing','Record the pressure shown on the gauge.','psi',50,95,1794996600000);
